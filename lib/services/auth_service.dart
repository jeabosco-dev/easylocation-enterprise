// lib/services/auth_service.dart

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:easylocation_mvp/models/user_model.dart';
import 'package:easylocation_mvp/models/community_goal_model.dart';
import 'package:easylocation_mvp/services/user_service.dart';
import 'package:easylocation_mvp/services/config_service.dart';
import 'package:easylocation_mvp/services/goal_tracking_service.dart';
import 'package:easylocation_mvp/constants/all_constants.dart';

class UiException implements Exception {
  final String message;
  UiException(this.message);
  @override
  String toString() => message;
}

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final UserService _userService = UserService();
  final GoalTrackingService _goalService = GoalTrackingService();

  static bool isMfaFirstFactorError(String? code) {
    return code == 'unsupported-first-factor' ||
        code == 'multi-factor-info-required';
  }

  Future<void> linkEmailToPhoneAccount({
    required String email,
    required String password,
  }) async {
    try {
      final user = _auth.currentUser;
      if (user == null) {
        throw UiException("Aucun utilisateur connecté au téléphone.");
      }

      AuthCredential credential = EmailAuthProvider.credential(
        email: email,
        password: password,
      );

      await user.linkWithCredential(credential);

      await _userService.updateProfile(user.uid, {
        'email': email,
        'statut_web': 'active',
      });
    } on FirebaseAuthException catch (e) {
      if (e.code == 'provider-already-linked') {
        throw UiException("Cet utilisateur est déjà lié à un email.");
      } else if (e.code == 'email-already-in-use') {
        throw UiException("Cet email est déjà utilisé par un autre compte.");
      }
      await Sentry.captureException(e);
      throw UiException("Erreur Firebase : ${e.message}");
    } catch (e) {
      await Sentry.captureException(e);
      throw UiException("Une erreur est survenue lors de l'activation web.");
    }
  }

  Future<void> checkRegistrationAvailability(String phoneNumber) async {
    try {
      final existingUser = await _userService.getUserByPhoneNumber(phoneNumber);
      if (existingUser != null) {
        throw UiException(
          "Ce numéro est déjà associé à un compte. Veuillez vous connecter.",
        );
      }
    } catch (e) {
      if (e is UiException) rethrow;
      await Sentry.captureException(e);
      throw UiException("Erreur lors de la vérification du numéro.");
    }
  }

  Future<void> verifyNewPhoneNumber({
    required String phoneNumber,
    required void Function(PhoneAuthCredential) onVerificationCompleted,
    required void Function(FirebaseAuthException) onVerificationFailed,
    required void Function(String, int?) codeSent,
    required void Function(String) codeAutoRetrievalTimeout,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    if (kIsWeb) {
      // Sur le Web, Firebase Auth utilise signInWithPhoneNumber (gère reCAPTCHA automatiquement)
      try {
        final ConfirmationResult confirmationResult =
            await _auth.signInWithPhoneNumber(phoneNumber);
        // On déclenche codeSent avec le verificationId généré pour naviguer vers VerificationOtpPage
        codeSent(confirmationResult.verificationId, null);
      } on FirebaseAuthMultiFactorException catch (e) {
        unawaited(
          Sentry.captureMessage(
            'Web phone auth blocked by MFA resolver',
            level: SentryLevel.warning,
            withScope: (scope) {
              scope.setTag('auth_flow', 'web_otp');
              scope.setContexts('mfa', {'factors': e.resolver.hints.length});
            },
          ),
        );
        onVerificationFailed(
          FirebaseAuthException(
            code: 'unsupported-first-factor',
            message:
                'Ce compte possède une authentification multi-facteurs (MFA). Connectez-vous via le portail admin.',
          ),
        );
      } on FirebaseAuthException catch (e) {
        if (isMfaFirstFactorError(e.code)) {
          unawaited(
            Sentry.captureMessage(
              'Web phone auth unsupported first factor (MFA account)',
              level: SentryLevel.warning,
              withScope: (scope) {
                scope.setTag('auth_flow', 'web_otp');
                scope.setTag('firebase_auth_code', e.code);
              },
            ),
          );
        }
        onVerificationFailed(e);
      } catch (e, s) {
        await Sentry.captureException(e, stackTrace: s);
        onVerificationFailed(
          FirebaseAuthException(
            code: 'web-phone-auth-error',
            message: e.toString(),
          ),
        );
      }
      return;
    }

    // Sur Android / iOS natif : flux SMS OTP standard
    await _auth.verifyPhoneNumber(
      phoneNumber: phoneNumber,
      timeout: timeout,
      verificationCompleted: onVerificationCompleted,
      verificationFailed: (FirebaseAuthException e) {
        if (isMfaFirstFactorError(e.code)) {
          unawaited(
            Sentry.captureMessage(
              'Mobile verifyPhoneNumber rejected MFA account first factor',
              level: SentryLevel.warning,
              withScope: (scope) {
                scope.setTag('auth_flow', 'mobile_otp');
                scope.setTag('firebase_auth_code', e.code);
              },
            ),
          );
        }
        onVerificationFailed(e);
      },
      codeSent: codeSent,
      codeAutoRetrievalTimeout: codeAutoRetrievalTimeout,
    );
  }

  Future<UserModel> signInUser(PhoneAuthCredential credential) async {
    try {
      final userCredential = await _auth.signInWithCredential(credential);
      final firebaseUser = userCredential.user;
      if (firebaseUser == null) {
        throw UiException("Échec de l'authentification.");
      }

      final userProfile = await _userService.getUser(firebaseUser.uid);
      if (userProfile == null) {
        throw UiException(
          "Profil introuvable. Veuillez finaliser votre inscription.",
        );
      }

      unawaited(_firestore
          .collection(FirestoreCollections.utilisateurs)
          .doc(firebaseUser.uid)
          .update({
        'isVerified': true,
        'updatedAt': FieldValue.serverTimestamp(),
      }).catchError((e) => Sentry.captureException(e)));

      return userProfile;
    } catch (e) {
      if (e is UiException) rethrow;
      Sentry.captureException(e);
      throw UiException("Erreur de connexion.");
    }
  }

  Future<User> signInAndSyncUser(
    PhoneAuthCredential credential, {
    required bool estLocataire,
    required Map<String, dynamic> userData,
    required ConfigService config,
    String? referrerId,
  }) async {
    try {
      // --- 1. SÉCURITÉ PARTENAIRE (B2B) ---
      if (referrerId != null && referrerId.startsWith('PART-')) {
        final partnerDoc =
            await _firestore.collection('partenaires').doc(referrerId).get();

        if (partnerDoc.exists) {
          final pData = partnerDoc.data()!;
          final bool isActive = pData['is_active'] ?? false;
          final String status = pData['status'] ?? 'inactive';

          if (!isActive || status != 'active') {
            throw UiException(
              "Ce code partenaire n'est plus valide. Veuillez contacter le support.",
            );
          }
        } else {
          throw UiException("Code partenaire introuvable.");
        }
      }

      // --- 2. AUTHENTIFICATION FIREBASE ---
      final userCredential = await _auth.signInWithCredential(credential);
      final firebaseUser = userCredential.user;
      if (firebaseUser == null) {
        throw UiException("Erreur d'identité Firebase.");
      }

      // Garde-fou anti-auto-parrainage
      final String? safeReferrerId =
          (referrerId != null && referrerId.trim().isNotEmpty && referrerId != firebaseUser.uid)
              ? referrerId.trim()
              : null;

      // --- 3. PRÉPARATION DES DONNÉES & STRUCTURE REFERRAL ---
      Map<String, dynamic> processedUserData = Map.from(userData);

      if (safeReferrerId != null && !processedUserData.containsKey('referral')) {
        processedUserData['referral'] = {
          'type': safeReferrerId.startsWith('PART-') ? 'partner' : 'user',
          'id': safeReferrerId,
          'referrerId': safeReferrerId,
          'source': 'qr',
          'createdAt': FieldValue.serverTimestamp(),
        };
      }

      final Map<String, dynamic> completeUserData = {
        ...processedUserData,
        if (safeReferrerId != null) 'referrerId': safeReferrerId,
        'isFirstPaymentDone': false,
        'createdAt': FieldValue.serverTimestamp(),
      };

      final String roleInitial = estLocataire ? 'locataire' : 'bailleur';
      final newUser = UserModel.fromMap(completeUserData, firebaseUser.uid);

      // --- 4. SYNCHRONISATION DU PROFIL ---
      await _userService.syncUser(newUser, roleInitial, completeUserData);

      // --- 4.1 AUTOMATISATION POUR LE PARRAIN (ENREGISTREMENT DANS SON RÉSEAU) ---
      if (safeReferrerId != null) {
        try {
          String prenomFilleul = userData['prenom'] ?? 'Utilisateur';
          String nomFilleul = userData['nom'] ?? '';
          String maskedName =
              "$prenomFilleul ${nomFilleul.isNotEmpty ? '${nomFilleul[0]}.' : ''}";

          // Écriture automatique dans la sous-collection du parrain (PART- ou UID)
          await _firestore
              .collection('partenaires')
              .doc(safeReferrerId)
              .collection('filleuls')
              .doc(firebaseUser.uid)
              .set({
            'uid': firebaseUser.uid,
            'masked_name': maskedName,
            'statut': 'Inscrit',
            'date': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));

          // Inscription et mise à jour des stats globales du parrain
          await _firestore.collection('partenaires').doc(safeReferrerId).set({
            'stats_comptes': FieldValue.increment(1),
            'last_activity': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } catch (e) {
          debugPrint(
            "⚠️ Erreur lors de l'enregistrement automatique chez le parrain : $e",
          );
        }
      }

      // --- 5. ATTRIBUTION DU BONUS ET CRÉATION DU WALLET (UNIQUEMENT POUR LES LOCATAIRES) ---
      if (estLocataire &&
          config.isWelcomeBonusActive &&
          config.welcomeBonusAmount > 0) {
        DateTime expiry =
            DateTime.now().add(Duration(days: config.welcomeBonusDurationDays));

        await _firestore
            .collection(FirestoreCollections.wallets)
            .doc(firebaseUser.uid)
            .set({
          'userId': firebaseUser.uid,
          'phoneNumber': userData['telephone'] ?? '',
          'balance': 0.0,
          'bonusBalance': config.welcomeBonusAmount.toDouble(),
          'cashback_balance': 0.0,
          'commission_balance': 0.0,
          'pendingRefund': 0.0,
          'bonusExpiryDate': Timestamp.fromDate(expiry),
          'welcomeBonusApplied': true,
          'currency': 'USD',
          'last_update': FieldValue.serverTimestamp(),
          'accountType': roleInitial,
          'status': 'active',
          'isSuspended': false,
          'ville': userData['ville'] ?? 'Bukavu',
        }, SetOptions(merge: true));

        debugPrint(
          "🎁 Bonus de bienvenue de ${config.welcomeBonusAmount} USD attribué au locataire",
        );
      } else {
        await _firestore
            .collection(FirestoreCollections.wallets)
            .doc(firebaseUser.uid)
            .set({
          'userId': firebaseUser.uid,
          'phoneNumber': userData['telephone'] ?? '',
          'balance': 0.0,
          'bonusBalance': 0.0,
          'bonusExpiryDate': null,
          'welcomeBonusApplied': false,
          'currency': 'USD',
          'accountType': roleInitial,
          'status': 'active',
          'last_update': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      // --- 6. TRACKING DU CHALLENGE COMMUNAUTAIRE ---
      String userVille = userData['ville'] ?? 'Bukavu';
      unawaited(_goalService.trackAction(
        ville: userVille,
        type: MissionType.inscriptions,
      ));

      return firebaseUser;
    } catch (e, stack) {
      if (e is UiException) rethrow;
      await Sentry.captureException(e, stackTrace: stack);
      throw UiException("Erreur lors de la création de votre profil.");
    }
  }

  Future<String?> getCurrentUserRole() async {
    final user = _auth.currentUser;
    if (user == null) return null;

    try {
      final doc = await _firestore
          .collection(FirestoreCollections.utilisateurs)
          .doc(user.uid)
          .get();
      if (doc.exists) {
        return doc.data()?['role'] as String?;
      }
    } catch (e) {
      debugPrint("Erreur récupération rôle : $e");
    }
    return null;
  }

  Future<void> signOut() async => await _auth.signOut();
  User? getCurrentUser() => _auth.currentUser;
}
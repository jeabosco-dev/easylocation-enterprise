// lib/services/user_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import '../models/user_model.dart';
import 'package:easylocation_mvp/constants/all_constants.dart';

// =========================================================================
// 🛑 OPTIMISATION PERFORMANCE (COMPUTE)
// =========================================================================

class _UserParsingData {
  final Map<String, dynamic> data;
  final String uid;
  _UserParsingData(this.data, this.uid);
}

Future<UserModel> _parseUserModelData(_UserParsingData input) async {
  return UserModel.fromMap(input.data, input.uid);
}

// =========================================================================
// 🚀 SERVICE UNIQUE : USER SERVICE
// =========================================================================

class UserService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final String _collection = FirestoreCollections.utilisateurs;

  /// Méthode utilitaire pour gérer les erreurs transitoires (Retry avec Backoff)
  Future<T> _retryWithBackoff<T>(
    Future<T> Function() operation, {
    int retries = 3,
  }) async {
    int attempt = 0;
    while (true) {
      try {
        return await operation();
      } catch (e) {
        attempt++;
        if (attempt >= retries ||
            (e is FirebaseException && e.code != 'unavailable')) {
          rethrow;
        }
        await Future.delayed(Duration(seconds: (attempt * 2))); // 2s, 4s, 6s
      }
    }
  }

  /// 1. RÉCUPÉRATION (Par UID)
  Future<UserModel?> getUser(String uid) async {
    if (uid.isEmpty) return null;

    try {
      final doc = await _retryWithBackoff(
        () => _db
            .collection(_collection)
            .doc(uid)
            .get()
            .timeout(const Duration(seconds: 15)),
      );

      if (!doc.exists || doc.data() == null) return null;

      return await compute(
        _parseUserModelData,
        _UserParsingData(doc.data()!, doc.id),
      );
    } catch (e, stackTrace) {
      debugPrint("🚨 Erreur UserService.getUser: $e");
      await Sentry.captureException(e, stackTrace: stackTrace);
      return null;
    }
  }

  /// 2. MISE À JOUR DU PROFIL
  Future<void> updateProfile(String uid, Map<String, dynamic> updates) async {
    if (uid.isEmpty) return;

    try {
      await _retryWithBackoff(() async {
        final userDoc = await _db.collection(_collection).doc(uid).get();
        if (!userDoc.exists) throw Exception("Utilisateur introuvable");

        final data = userDoc.data()!;
        final String? oldPhone = data['telephone'];
        final String? newPhone = updates['telephone'];
        final String currentSecurityRole = data['role'] ?? 'locataire';

        final WriteBatch batch = _db.batch();

        batch.update(_db.collection(_collection).doc(uid), {
          ...updates,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        if (newPhone != null && oldPhone != null && newPhone != oldPhone) {
          batch.delete(_db.collection('phone_index').doc(oldPhone));
          batch.set(_db.collection('phone_index').doc(newPhone), {
            'uid': uid,
            'role': currentSecurityRole,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
        return await batch.commit();
      });
    } catch (e, stackTrace) {
      debugPrint("🚨 Erreur updateProfile: $e");
      await Sentry.captureException(e, stackTrace: stackTrace);
      rethrow;
    }
  }

  /// 3. RÉCUPÉRATION PAR TÉLÉPHONE (Optimisé : Accès direct par index uniquement)
  Future<UserModel?> getUserByPhoneNumber(String phoneNumber) async {
    if (phoneNumber.isEmpty) return null;

    try {
      return await _retryWithBackoff(() async {
        final indexDoc = await _db
            .collection('phone_index')
            .doc(phoneNumber)
            .get()
            .timeout(const Duration(seconds: 15));

        if (indexDoc.exists) {
          final String? uid = indexDoc.data()?['uid'];
          if (uid != null) return await getUser(uid);
        }

        debugPrint("DEBUG: Numéro non trouvé dans l'index : $phoneNumber");
        return null;
      });
    } catch (e, stackTrace) {
      debugPrint("🚨 Erreur getUserByPhoneNumber: $e");
      await Sentry.captureException(e, stackTrace: stackTrace);
      return null;
    }
  }

  /// 4. SYNCHRONISATION MULTI-RÔLE
  Future<void> syncUser(
    UserModel user,
    String newRole, [
    Map<String, dynamic>? rawData,
  ]) async {
    if (user.uid.isEmpty) return;

    try {
      await _retryWithBackoff(() async {
        final WriteBatch batch = _db.batch();
        final userRef = _db.collection(_collection).doc(user.uid);
        final String roleLower = newRole.toLowerCase();

        final doc = await userRef.get();

        // Extraction sécurisée du parrainage s'il est présent dans rawData
        final referral = rawData?['referral'];
        final String? finalReferrerId = rawData?['referrerId'];

        if (doc.exists) {
          final existingData = doc.data()!;
          final String currentSecurityRole = existingData['role'] ?? roleLower;

          // Nettoyage de rawData pour éviter d'écraser referral et referrerId par mégarde
          final Map<String, dynamic> safeRawData =
              Map<String, dynamic>.from(rawData ?? {});
          safeRawData.remove('referral');
          safeRawData.remove(
            'referrerId',
          ); // 🛡️ PROTECTION CRITIQUE : Évite d'effacer le parrain existant lors d'un ajout de rôle

          final Map<String, dynamic> updatePayload = {
            'roles': FieldValue.arrayUnion([roleLower]),
            'activeRole': roleLower,
            'updatedAt': FieldValue.serverTimestamp(),
            ...safeRawData,
            // 🔐 Sécurité : force la valeur à false si le champ est absent
            'isBlocked': existingData['isBlocked'] ?? false,
          };

          // Intégration du referral si fourni et absent de l'existant
          if (referral != null && existingData['referral'] == null) {
            updatePayload['referral'] = referral;
          }

          // Intégration du referrerId si fourni et absent de l'existant
          final dynamic rawExistingReferrer = existingData['referrerId'];
          final String? existingReferrer =
              rawExistingReferrer is String ? rawExistingReferrer : null;
          if (finalReferrerId != null &&
              finalReferrerId.isNotEmpty &&
              (existingReferrer == null || existingReferrer.isEmpty)) {
            updatePayload['referrerId'] = finalReferrerId;
          }

          batch.update(userRef, updatePayload);

          if (user.telephone.isNotEmpty) {
            batch.set(
              _db.collection('phone_index').doc(user.telephone),
              {
                'uid': user.uid,
                'role': currentSecurityRole,
                'updatedAt': FieldValue.serverTimestamp(),
              },
              SetOptions(merge: true),
            );
          }
        } else {
          final data = user.toMap();
          data['roles'] = [roleLower];
          data['activeRole'] = roleLower;
          data['role'] = roleLower;

          // 🔐 Nouvel utilisateur : actif par défaut
          data['isBlocked'] = false;

          // 🎁 Intégration garantie et propre du parrainage pour un nouveau compte
          if (referral != null) {
            data['referral'] = referral;
          }
          if (finalReferrerId != null && finalReferrerId.isNotEmpty) {
            data['referrerId'] = finalReferrerId;
          }

          data['createdAt'] = FieldValue.serverTimestamp();
          data['updatedAt'] = FieldValue.serverTimestamp();

          batch.set(userRef, data);

          if (user.telephone.isNotEmpty) {
            batch.set(_db.collection('phone_index').doc(user.telephone), {
              'uid': user.uid,
              'role': roleLower,
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }
        }
        return await batch.commit();
      });
      await FirebaseAuth.instance.currentUser?.getIdToken(true);
    } catch (e, stackTrace) {
      debugPrint("🚨 Erreur syncUser: $e");
      await Sentry.captureException(e, stackTrace: stackTrace);
      rethrow;
    }
  }

  /// 5. VÉRIFICATION DE DISPONIBILITÉ
  Future<bool> isPhoneNumberInUse(String phone) async {
    if (phone.isEmpty) return false;
    try {
      return await _retryWithBackoff(() async {
        final indexDoc = await _db.collection('phone_index').doc(phone).get();
        return indexDoc.exists;
      });
    } catch (e) {
      return false;
    }
  }

  /// 6. MISE À JOUR DU TOKEN FCM
  Future<void> updateFCMToken(String uid) async {
    if (uid.isEmpty) return;
    try {
      String? token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await _retryWithBackoff(
          () => _db.collection(_collection).doc(uid).update({
            'fcmToken': token,
            'lastTokenUpdate': FieldValue.serverTimestamp(),
          }),
        );
      }
    } catch (e, stackTrace) {
      debugPrint("🚨 Erreur updateFCMToken: $e");
      await Sentry.captureException(e, stackTrace: stackTrace);
    }
  }
}
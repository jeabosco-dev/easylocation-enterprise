// lib/screens/verification_otp_page.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show
        FilteringTextInputFormatter,
        LengthLimitingTextInputFormatter,
        PlatformException;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:async';
import 'package:provider/provider.dart';
import 'package:easylocation_mvp/services/auth_service.dart';
import 'package:easylocation_mvp/services/user_service.dart';
import 'package:easylocation_mvp/services/referral_service.dart';
import 'package:easylocation_mvp/models/user_model.dart';
import 'package:easylocation_mvp/providers/user_profile_provider.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'dart:developer' as developer;

class VerificationOtpPage extends StatefulWidget {
  final String verificationId;
  final bool estInscription;
  final bool? estLocataire;
  final String? telephone;
  final UserModel? userData;

  // Données pour l'inscription
  final String? nom;
  final String? postnom;
  final String? prenom;
  final String? genre;
  final String? email;
  final String? numeroMaison;
  final String? avenue;
  final String? quartier;
  final String? commune;
  final String? referrerId;

  // Données de parrainage structurées
  final Map<String, dynamic>? referral;

  // Structure de l'adresse complète
  final Map<String, dynamic> adresseComplete;

  final PhoneAuthCredential? autoCredential;

  const VerificationOtpPage({
    super.key,
    required this.verificationId,
    required this.estInscription,
    this.estLocataire,
    this.telephone,
    this.userData,
    this.nom,
    this.postnom,
    this.prenom,
    this.genre,
    this.email,
    this.numeroMaison,
    this.avenue,
    this.quartier,
    this.commune,
    this.referrerId,
    this.referral,
    required this.adresseComplete,
    this.autoCredential,
  });

  @override
  State<VerificationOtpPage> createState() => _VerificationOtpPageState();
}

class _VerificationOtpPageState extends State<VerificationOtpPage> {
  final _otpCtrl = TextEditingController();
  final AuthService _authService = AuthService();
  final UserService _userService = UserService();

  bool _isLoading = false;
  bool _isProcessing = false;
  bool _isOtpVisible = false;
  late String _currentVerificationId;
  int _resendCountdown = 60;
  Timer? _resendTimer;

  @override
  void initState() {
    super.initState();

    _currentVerificationId = widget.verificationId;

    debugPrint("========== VerificationOtpPage ==========");
    debugPrint("verificationId = ${widget.verificationId}");
    debugPrint(
      "autoCredential = ${widget.autoCredential != null}",
    );

    if (widget.autoCredential != null) {
      debugPrint("Connexion automatique lancée");

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _handleVerification(
            credential: widget.autoCredential,
          );
        }
      });
    } else {
      debugPrint("Connexion manuelle (OTP)");
      _startResendTimer();
    }
  }

  Future<void> _processCredentialAndSync(
    PhoneAuthCredential credential,
  ) async {
    try {
      debugPrint("========== SIGN IN ==========");
      debugPrint("Avant signInWithCredential");

      final authResult =
          await FirebaseAuth.instance.signInWithCredential(credential);

      debugPrint("signInWithCredential OK");
      debugPrint("uid = ${authResult.user?.uid}");

      final user = authResult.user;

      if (user == null) {
        throw Exception("Échec de l'authentification.");
      }

      final String roleCible =
          widget.estLocataire == true ? 'locataire' : 'bailleur';

      UserModel finalUser;

      if (widget.estInscription) {
        // 🔍 SÉCURITÉ DE SECOURS & NORMALISATION B2B/C2C
        String? finalReferrerId = widget.referrerId;
        Map<String, dynamic>? finalReferralMap = widget.referral;

        if (finalReferrerId == null || finalReferrerId.isEmpty) {
          try {
            final pendingRef = await ReferralService.getPendingReferral();
            if (pendingRef != null && pendingRef.id.isNotEmpty) {
              final String resolvedRefId = pendingRef.id;
              finalReferrerId = resolvedRefId;

              // 🎯 Distinction automatique B2B vs C2C
              final String referralType =
                  resolvedRefId.startsWith('PART-') ? 'partner' : 'user';

              finalReferralMap = {
                'type': referralType,
                'id': resolvedRefId,
                'source': 'qr',
                'createdAt': FieldValue.serverTimestamp(),
              };
              debugPrint(
                "🎯 [OTP Fallback] Parrain récupéré ($referralType) : $resolvedRefId",
              );
            }
          } catch (_) {}
        } else {
          final String resolvedRefId = finalReferrerId;
          // S'assurer que le type est cohérent et ajusté dynamiquement s'il vient des arguments
          final String referralType =
              resolvedRefId.startsWith('PART-') ? 'partner' : 'user';
          finalReferralMap ??= {};
          finalReferralMap['type'] = referralType;
          finalReferralMap['id'] = resolvedRefId;
          finalReferralMap['source'] ??= 'qr';
          finalReferralMap['createdAt'] ??= FieldValue.serverTimestamp();
        }

        final Map<String, dynamic> rawData = {
          'nom': widget.nom ?? '',
          'postnom': widget.postnom ?? '',
          'prenom': widget.prenom ?? '',
          'genre': widget.genre ?? 'M',
          'email': widget.email,
          'numeroMaison': widget.numeroMaison ?? '',
          'avenue': widget.avenue ?? '',
          'quartier': widget.quartier ?? '',
          'commune': widget.commune ?? '',
          'telephone': widget.telephone ?? '',
          'referrerId': finalReferrerId,
          'referral': finalReferralMap,
          'adresse_complete': widget.adresseComplete,
        };

        final existingProfile = await _userService.getUserByPhoneNumber(
          widget.telephone!,
        );

        if (existingProfile != null) {
          final List<String> updatedRoles =
              List<String>.from(existingProfile.roles);

          if (!updatedRoles.contains(roleCible)) {
            updatedRoles.add(roleCible);
          }

          finalUser = existingProfile.copyWith(
            roles: updatedRoles,
            activeRole: roleCible,
            referrerId: finalReferrerId ?? existingProfile.referrerId,
          );
        } else {
          finalUser = UserModel(
            uid: user.uid,
            nom: widget.nom ?? '',
            postnom: widget.postnom ?? '',
            prenom: widget.prenom ?? '',
            genre: widget.genre ?? 'M',
            telephone: widget.telephone ?? '',
            email: widget.email,
            numeroMaison: widget.numeroMaison ?? '',
            avenue: widget.avenue ?? '',
            quartier: widget.quartier ?? '',
            commune: widget.commune ?? '',
            roles: [roleCible],
            activeRole: roleCible,
            isVerified: true,
            referrerId: finalReferrerId,
          );
        }

        debugPrint("Début syncUser");

        await _userService.syncUser(
          finalUser,
          roleCible,
          rawData,
        );

        debugPrint("syncUser OK");

        // 🧹 NETTOYAGE FINAL : On efface le parrainage local SEULEMENT MAINTENANT que c'est enregistré dans Firestore
        await ReferralService.clearPendingReferral();
        debugPrint(
          "🧹 Parrainage en attente nettoyé avec succès après synchronisation réussie.",
        );
      } else {
        finalUser = widget.userData!.copyWith(
          activeRole: widget.userData!.activeRole.isEmpty
              ? roleCible
              : widget.userData!.activeRole,
        );

        debugPrint("Début syncUser");

        await _userService.syncUser(
          finalUser,
          finalUser.activeRole,
        );

        debugPrint("syncUser OK");
      }

      try {
        debugPrint("Début updateFCMToken");

        await _userService.updateFCMToken(user.uid);

        debugPrint("updateFCMToken OK");
      } catch (e) {
        debugPrint("Erreur silencieuse FCM : $e");
      }

      await user.getIdToken(true);

      if (!mounted) return;

      final userProvider = Provider.of<UserProfileProvider>(
        context,
        listen: false,
      );

      developer.log(
        "DEBUG OTP : Forçage du chargement Firestore "
        "pour le UID : ${user.uid}",
      );

      debugPrint("Début loadUser");

      await userProvider.loadUser(user.uid);

      debugPrint("loadUser OK");

      if (!mounted) return;

      if (userProvider.userData != null) {
        developer.log(
          "DEBUG OTP : Synchronisation réussie. "
          "Rôle actif chargé : "
          "${userProvider.userData!.activeRole}",
        );
      } else {
        userProvider.setUser(finalUser);

        developer.log(
          "WARN OTP : Profil Firestore indisponible "
          "au premier appel, repli sur l'instance locale.",
        );
      }

      debugPrint("Navigation vers Home");

      Navigator.of(context).pushNamedAndRemoveUntil(
        '/',
        (route) => false,
      );
    } on PlatformException catch (e, stack) {
      debugPrint(
        "============== PLATFORM EXCEPTION ==============",
      );
      debugPrint("code : ${e.code}");
      debugPrint("message : ${e.message}");
      debugPrint("details : ${e.details}");

      await Sentry.captureException(
        e,
        stackTrace: stack,
      );

      rethrow;
    } on FirebaseAuthException catch (e) {
      _handleFirebaseError(e);
      rethrow;
    } catch (e, stackTrace) {
      debugPrint(
        "========== ERREUR _processCredentialAndSync ==========",
      );
      debugPrint(e.toString());
      debugPrint(stackTrace.toString());

      await Sentry.captureException(
        e,
        stackTrace: stackTrace,
      );

      _showError(
        "Oups ! Un problème de synchronisation est survenu.",
      );

      await _authService.signOut();

      rethrow;
    }
  }

  void _handleFirebaseError(FirebaseAuthException e) {
    debugPrint("========== FirebaseAuthException ==========");
    debugPrint("Code : ${e.code}");
    debugPrint("Message : ${e.message}");

    String message;

    switch (e.code) {
      case 'invalid-verification-code':
        message = "Le code saisi est incorrect. Vérifiez-le et réessayez.";
        break;

      case 'session-expired':
        message = "Le code a expiré. Veuillez demander un nouveau code.";
        break;

      case 'too-many-requests':
        message = "Trop de tentatives ! Patientez un instant.";
        break;

      default:
        message = "Une erreur est survenue (${e.code}).";
    }

    _showError(message);
  }

  Future<void> _handleVerification({
    PhoneAuthCredential? credential,
  }) async {
    if (_isProcessing) return;

    if (credential == null) {
      final otp = _otpCtrl.text.trim();

      if (otp.length != 6) {
        _showError("Veuillez entrer le code à 6 chiffres.");
        return;
      }

      if (_currentVerificationId.isEmpty) {
        _showError(
          "Session de vérification manquante. Veuillez renvoyer un code.",
        );
        return;
      }

      credential = PhoneAuthProvider.credential(
        verificationId: _currentVerificationId,
        smsCode: otp,
      );
    }

    setState(() {
      _isLoading = true;
      _isProcessing = true;
    });

    try {
      await _processCredentialAndSync(credential)
          .timeout(const Duration(seconds: 45));
    } on TimeoutException {
      _showError(
        "Délai d'attente dépassé. Vérifiez votre connexion.",
      );
    } on PlatformException catch (e, stack) {
      debugPrint(
        "============== PLATFORM EXCEPTION ==============",
      );
      debugPrint("code : ${e.code}");
      debugPrint("message : ${e.message}");
      debugPrint("details : ${e.details}");

      await Sentry.captureException(
        e,
        stackTrace: stack,
      );

      _showError("PlatformException : ${e.code}");
    } on FirebaseAuthException catch (e) {
      _handleFirebaseError(e);
    } catch (e, stack) {
      debugPrint("============== AUTRE ERREUR ==============");
      debugPrint(e.toString());

      await Sentry.captureException(
        e,
        stackTrace: stack,
      );

      _showError(e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isProcessing = false;
        });
      }
    }
  }

  void _startResendTimer() {
    setState(() => _resendCountdown = 60);

    _resendTimer?.cancel();

    _resendTimer = Timer.periodic(
      const Duration(seconds: 1),
      (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }

        if (_resendCountdown == 0) {
          setState(() => timer.cancel());
        } else {
          setState(() => _resendCountdown--);
        }
      },
    );
  }

  Future<void> _resendCode() async {
    if (widget.telephone == null || _isLoading) return;

    setState(() => _isLoading = true);

    try {
      await _authService.verifyNewPhoneNumber(
        phoneNumber: widget.telephone!,
        onVerificationCompleted: (cred) =>
            _handleVerification(credential: cred),
        onVerificationFailed: (e) {
          if (!mounted) return;
          setState(() => _isLoading = false);
          _handleFirebaseError(e);
        },
        codeSent: (id, _) {
          if (!mounted) return;

          setState(() {
            _currentVerificationId = id;
            _isLoading = false;
          });

          _startResendTimer();

          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Un nouveau code a été envoyé."),
            ),
          );
        },
        codeAutoRetrievalTimeout: (_) {
          if (mounted) {
            setState(() => _isLoading = false);
          }
        },
      );
    } catch (e) {
      if (!mounted) return;

      setState(() => _isLoading = false);

      _showError("Échec du renvoi du code.");
    }
  }

  void _showError(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.redAccent,
      ),
    );
  }

  @override
  void dispose() {
    _otpCtrl.dispose();
    _resendTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vérification'),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          children: [
            const Icon(
              Icons.mark_email_read_outlined,
              size: 80,
              color: Colors.blue,
            ),
            const SizedBox(height: 24),
            const Text(
              "Saisissez le code",
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              "Code envoyé au ${widget.telephone}",
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 40),
            TextField(
              controller: _otpCtrl,
              obscureText: !_isOtpVisible,
              obscuringCharacter: '•',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 24,
                letterSpacing: 8,
                fontWeight: FontWeight.bold,
              ),
              decoration: InputDecoration(
                hintText: "000000",
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                suffixIcon: IconButton(
                  icon: Icon(
                    _isOtpVisible ? Icons.visibility : Icons.visibility_off,
                    color: Colors.grey,
                  ),
                  onPressed: () {
                    setState(() {
                      _isOtpVisible = !_isOtpVisible;
                    });
                  },
                ),
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
            ),
            const SizedBox(height: 24),
            _resendCountdown > 0
                ? Text("Renvoyer dans $_resendCountdown s")
                : TextButton(
                    onPressed: _resendCode,
                    child: const Text("Renvoyer le code"),
                  ),
            const SizedBox(height: 40),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: _isLoading ? null : () => _handleVerification(),
                child: _isLoading
                    ? const CircularProgressIndicator(
                        color: Colors.white,
                      )
                    : const Text("Confirmer"),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

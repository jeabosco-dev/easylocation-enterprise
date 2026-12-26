// lib/web_admin/mfa_verify_web.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:easylocation_mvp/constants/all_constants.dart';
import '../providers/user_profile_provider.dart';
import 'mfa_session_holder.dart';

class MfaVerifyWeb extends StatefulWidget {
  const MfaVerifyWeb({super.key});

  @override
  State<MfaVerifyWeb> createState() => _MfaVerifyWebState();
}

class _MfaVerifyWebState extends State<MfaVerifyWeb> {
  final TextEditingController _codeController = TextEditingController();
  bool _isLoading = false;
  String? _errorText;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  bool _hasAdministrativeAccess(String role, String direction) {
    final String formattedRole = role.trim().toUpperCase();
    final String formattedDirection = direction.trim().toUpperCase();
    if (formattedRole == 'SUPER_ADMIN') return true;
    return AppDepartments.allDirections.contains(formattedDirection);
  }

  Future<void> _verifyCode() async {
    if (_isLoading) return;

    final resolver = MfaSessionHolder.instance.pendingResolver;
    if (resolver == null) {
      _showSnackBar(
        "Session MFA expirée. Veuillez vous reconnecter.",
        Colors.orange,
      );
      if (mounted) context.go('/');
      return;
    }

    final String code = _codeController.text.trim();
    if (code.length != 6 || int.tryParse(code) == null) {
      setState(() => _errorText = "Entrez le code à 6 chiffres de votre application.");
      return;
    }

    setState(() {
      _isLoading = true;
      _errorText = null;
    });

    try {
      TotpMultiFactorInfo? totpInfo;
      for (final hint in resolver.hints) {
        if (hint is TotpMultiFactorInfo) {
          totpInfo = hint;
          break;
        }
      }

      if (totpInfo == null) {
        throw FirebaseAuthException(
          code: 'no-mfa-factor',
          message: 'Aucun facteur TOTP trouvé sur ce compte.',
        );
      }

      final MultiFactorAssertion assertion =
          await TotpMultiFactorGenerator.getAssertionForSignIn(
        totpInfo.uid,
        code,
      );

      final UserCredential credential = await resolver.resolveSignIn(assertion);
      final String uid = credential.user!.uid;

      final DocumentSnapshot adminDoc = await FirebaseFirestore.instance
          .collection(FirestoreCollections.utilisateurs)
          .doc(uid)
          .get();

      if (!mounted) return;

      if (!adminDoc.exists) {
        MfaSessionHolder.instance.clear();
        await FirebaseAuth.instance.signOut();
        _showSnackBar("Accès refusé : Fiche utilisateur introuvable.", Colors.red);
        context.go('/');
        return;
      }

      final data = adminDoc.data() as Map<String, dynamic>;
      final String statut = (data['statut'] ?? 'inactif').toString();
      final bool isBlocked = data['isBlocked'] == true;
      final String role = (data[UserFields.role] ?? 'locataire').toString();
      final String direction = (data[UserFields.direction] ?? 'AUCUNE').toString();
      final String prenom = (data['prenom'] ?? 'Admin').toString();

      if (statut != 'actif' || isBlocked || !_hasAdministrativeAccess(role, direction)) {
        MfaSessionHolder.instance.clear();
        await FirebaseAuth.instance.signOut();
        _showSnackBar("Accès refusé : Habilitations insuffisantes.", Colors.red);
        context.go('/');
        return;
      }

      MfaSessionHolder.instance.clear();

      final userProvider =
          Provider.of<UserProfileProvider>(context, listen: false);
      await userProvider.loadUser(uid);

      if (!mounted) return;
      _showSnackBar("2FA validée. Bienvenue au Hub, $prenom.", Colors.green);
      context.go('/dashboard');
    } on FirebaseAuthException catch (e) {
      debugPrint("❌ [MFA VERIFY] ${e.code} : ${e.message}");
      if (mounted) {
        setState(() {
          _errorText = switch (e.code) {
            'no-mfa-factor' => "Aucun facteur TOTP configuré sur ce compte.",
            'invalid-verification-code' => "Code TOTP invalide ou expiré.",
            'too-many-requests' => "Trop de tentatives. Réessayez plus tard.",
            _ => "Vérification impossible (${e.code}).",
          };
        });
      }
    } catch (e) {
      debugPrint("❌ [MFA VERIFY] Erreur : $e");
      if (mounted) {
        setState(() => _errorText = "Erreur inattendue lors de la validation.");
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _cancelAndReturn() {
    MfaSessionHolder.instance.clear();
    context.go('/');
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String? emailHint = MfaSessionHolder.instance.pendingEmail;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 440),
          padding: const EdgeInsets.all(36),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.verified_user_outlined, size: 52, color: Color(0xFF1E293B)),
              const SizedBox(height: 16),
              const Text(
                "Vérification 2FA (TOTP)",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                emailHint != null
                    ? "Ouvrez Google Authenticator ou Authy pour $emailHint et saisissez le code à 6 chiffres."
                    : "Ouvrez Google Authenticator ou Authy et saisissez le code à 6 chiffres.",
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.blueGrey, fontSize: 14),
              ),
              const SizedBox(height: 28),
              TextField(
                controller: _codeController,
                autofocus: true,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: const TextStyle(
                  fontSize: 28,
                  letterSpacing: 10,
                  fontWeight: FontWeight.bold,
                ),
                onSubmitted: (_) => _verifyCode(),
                decoration: InputDecoration(
                  counterText: "",
                  hintText: "000000",
                  errorText: _errorText,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _verifyCode,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1E293B),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Text("VALIDER LA CONNEXION", style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: _isLoading ? null : _cancelAndReturn,
                child: const Text("Retour à la connexion"),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
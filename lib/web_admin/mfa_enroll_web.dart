// lib/web_admin/mfa_enroll_web.dart

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

class MfaEnrollWeb extends StatefulWidget {
  const MfaEnrollWeb({super.key});

  @override
  State<MfaEnrollWeb> createState() => _MfaEnrollWebState();
}

class _MfaEnrollWebState extends State<MfaEnrollWeb> {
  final TextEditingController _codeController = TextEditingController();
  TotpSecret? _secret;
  String? _qrUri;
  bool _isGenerating = true;
  bool _isEnrolling = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _generateSecret();
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _generateSecret() async {
    setState(() {
      _isGenerating = true;
      _errorText = null;
    });

    try {
      final User? user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        if (mounted) context.go('/');
        return;
      }

      if (!user.emailVerified) {
        setState(() {
          _errorText =
              "Votre adresse e-mail doit être vérifiée dans Firebase Auth avant d'activer le TOTP.";
          _isGenerating = false;
        });
        return;
      }

      final MultiFactorSession session = await user.multiFactor.getSession();
      final TotpSecret secret =
          await TotpMultiFactorGenerator.generateSecret(session);

      final String accountName = user.email ?? user.uid;
      final String qrCodeUrl = await secret.generateQrCodeUrl(
        accountName: accountName,
        issuer: 'EasyLocation HQ',
      );

      if (mounted) {
        setState(() {
          _secret = secret;
          _qrUri = qrCodeUrl;
          _isGenerating = false;
        });
      }
    } on FirebaseAuthException catch (e) {
      debugPrint("❌ [MFA ENROLL INIT] ${e.code} : ${e.message}");
      if (mounted) {
        setState(() {
          _errorText = e.code == 'unverified-email'
              ? "Adresse e-mail non vérifiée. Vérifiez-la avant de continuer."
              : "Impossible de générer le secret TOTP (${e.code}).";
          _isGenerating = false;
        });
      }
    } catch (e) {
      debugPrint("❌ [MFA ENROLL INIT] Erreur : $e");
      if (mounted) {
        setState(() {
          _errorText = "Erreur lors de l'initialisation du secret TOTP.";
          _isGenerating = false;
        });
      }
    }
  }

  Future<void> _confirmEnrollment() async {
    if (_isEnrolling || _secret == null) return;

    final String code = _codeController.text.trim();
    if (code.length != 6 || int.tryParse(code) == null) {
      setState(() => _errorText = "Saisissez le code à 6 chiffres affiché dans votre app.");
      return;
    }

    final User? user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) context.go('/');
      return;
    }

    setState(() {
      _isEnrolling = true;
      _errorText = null;
    });

    try {
      final MultiFactorAssertion assertion =
          await TotpMultiFactorGenerator.getAssertionForEnrollment(
        _secret!,
        code,
      );

      await user.multiFactor.enroll(
        assertion,
        displayName: 'Authenticator Admin',
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("2FA TOTP activée avec succès."),
          backgroundColor: Colors.green,
        ),
      );
      context.go('/dashboard');
    } on FirebaseAuthException catch (e) {
      debugPrint("❌ [MFA ENROLL] ${e.code} : ${e.message}");
      if (mounted) {
        setState(() {
          _errorText = e.code == 'invalid-verification-code'
              ? "Code incorrect. Vérifiez l'heure automatique du téléphone."
              : "Échec de l'activation (${e.code}).";
        });
      }
    } catch (e) {
      debugPrint("❌ [MFA ENROLL] Erreur : $e");
      if (mounted) {
        setState(() => _errorText = "Erreur inattendue lors de l'enrôlement.");
      }
    } finally {
      if (mounted) setState(() => _isEnrolling = false);
    }
  }

  void _copySecretKey() {
    final key = _secret?.secretKey;
    if (key == null) return;
    Clipboard.setData(ClipboardData(text: key));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Clé secrète copiée dans le presse-papiers.")),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String? secretKey = _secret?.secretKey;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 480),
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.qr_code_2, size: 48, color: Color(0xFF1E293B)),
                const SizedBox(height: 12),
                const Text(
                  "Activer la 2FA (Google Authenticator / Authy)",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  "Scannez le QR code ou copiez la clé secrète, puis validez avec un code à 6 chiffres.",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.blueGrey, fontSize: 14),
                ),
                const SizedBox(height: 24),
                if (_isGenerating)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (_qrUri != null) ...[
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: QrImageView(
                        data: _qrUri!,
                        size: 200,
                        version: QrVersions.auto,
                      ),
                    ),
                  ),
                  if (secretKey != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              secretKey,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: "Copier la clé",
                            onPressed: _copySecretKey,
                            icon: const Icon(Icons.copy, size: 18),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  TextField(
                    controller: _codeController,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    maxLength: 6,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: const TextStyle(
                      fontSize: 24,
                      letterSpacing: 8,
                      fontWeight: FontWeight.bold,
                    ),
                    onSubmitted: (_) => _confirmEnrollment(),
                    decoration: InputDecoration(
                      counterText: "",
                      hintText: "000000",
                      labelText: "Code de confirmation (6 chiffres)",
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  if (_errorText != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _errorText!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.red, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _isEnrolling ? null : _confirmEnrollment,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1E293B),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: _isEnrolling
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Text("ACTIVER LE TOTP", style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ] else ...[
                  Text(
                    _errorText ?? "Impossible d'afficher le QR code.",
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.red),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _generateSecret,
                    child: const Text("Réessayer"),
                  ),
                ],
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => context.go('/dashboard'),
                  child: const Text("Plus tard"),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
// lib/web_admin/login_admin_web.dart

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ✅ ALIGNEMENT : Importation des constantes officielles pour la validation RBAC
import 'package:easylocation_mvp/constants/all_constants.dart';
import '../providers/user_profile_provider.dart';
import 'mfa_session_holder.dart';

class LoginAdminWeb extends StatefulWidget {
  const LoginAdminWeb({super.key});

  @override
  State<LoginAdminWeb> createState() => _LoginAdminWebState();
}

class _LoginAdminWebState extends State<LoginAdminWeb> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _rememberMe = false;

  @override
  void initState() {
    super.initState();
    MfaSessionHolder.instance.clear();
    _loadSavedEmail();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadSavedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    final String? savedEmail = prefs.getString('remembered_admin_email');
    if (savedEmail != null && mounted) {
      setState(() {
        _emailController.text = savedEmail;
        _rememberMe = true;
      });
    }
  }

  // 🔐 VALIDATION STRICTE DE L'ACCÈS ADMINISTRATIF
  bool _hasAdministrativeAccess(String role, String direction) {
    final String formattedRole = role.trim().toUpperCase();
    final String formattedDirection = direction.trim().toUpperCase();

    if (formattedRole == 'SUPER_ADMIN') return true;
    return AppDepartments.allDirections.contains(formattedDirection);
  }

  Future<void> _connexionAdmin() async {
    if (_isLoading) return;

    final emailInput = _emailController.text.trim();
    final passwordInput = _passwordController.text.trim();

    if (emailInput.isEmpty || passwordInput.isEmpty) {
      _showSnackBar("Veuillez remplir tous les champs", Colors.orange);
      return;
    }

    setState(() => _isLoading = true);

    try {
      debugPrint("🔑 [LOGIN] Étape 1 : Connexion Firebase Auth...");

      // 1. Authentification EXCLUSIVE via Firebase Auth (aucun mot de passe lu dans Firestore)
      final UserCredential userCredential =
          await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: emailInput,
        password: passwordInput,
      );

      final String uid = userCredential.user!.uid;

      debugPrint("🔍 [LOGIN] Étape 2 : Lecture du profil par UID ($uid)...");

      // 2. Lecture directe du document utilisateur par UID dans Firestore
      final DocumentSnapshot adminDoc = await FirebaseFirestore.instance
          .collection(FirestoreCollections.utilisateurs)
          .doc(uid)
          .get();

      if (!mounted) return;

      if (!adminDoc.exists) {
        MfaSessionHolder.instance.clear();
        await FirebaseAuth.instance.signOut();
        _showSnackBar("Accès refusé : Fiche utilisateur introuvable.", Colors.red);
        return;
      }

      final data = adminDoc.data() as Map<String, dynamic>;
      final String statut = (data['statut'] ?? 'inactif').toString();
      final bool isBlocked = data['isBlocked'] == true;
      final String role = (data[UserFields.role] ?? 'locataire').toString();
      final String direction = (data[UserFields.direction] ?? 'AUCUNE').toString();
      final String prenom = (data['prenom'] ?? 'Admin').toString();

      // Vérification du statut et du blocage
      if (statut != 'actif' || isBlocked) {
        MfaSessionHolder.instance.clear();
        await FirebaseAuth.instance.signOut();
        _showSnackBar(
          "ACCÈS REFUSÉ : Votre compte est actuellement $statut.",
          Colors.red.shade900,
        );
        return;
      }

      // Vérification des habilitations administratives
      if (!_hasAdministrativeAccess(role, direction)) {
        MfaSessionHolder.instance.clear();
        await FirebaseAuth.instance.signOut();
        _showSnackBar(
          "Accès refusé : Droits administratifs et direction de pôle insuffisants.",
          Colors.red,
        );
        return;
      }

      // 3. Sauvegarde locale de l'e-mail si "Se souvenir de moi" est coché
      final prefs = await SharedPreferences.getInstance();
      if (_rememberMe) {
        await prefs.setString('remembered_admin_email', emailInput);
      } else {
        await prefs.remove('remembered_admin_email');
      }

      // Connexion réussie sans MFA en attente : nettoyage du holder temporaire
      MfaSessionHolder.instance.clear();

      // 4. Chargement du profil dans le Provider avant la navigation
      if (mounted) {
        final userProvider =
            Provider.of<UserProfileProvider>(context, listen: false);
        await userProvider.loadUser(uid);

        if (!mounted) return;
        _showSnackBar("Accès autorisé. Bienvenue au Hub, $prenom.", Colors.green);
        context.go('/dashboard');
      }
    } on FirebaseAuthMultiFactorException catch (e) {
      debugPrint("🔐 [LOGIN] MFA requis : $e");
      MfaSessionHolder.instance.pendingResolver = e.resolver;
      MfaSessionHolder.instance.pendingEmail = emailInput;
      if (mounted) {
        context.go('/admin/mfa-verify');
      }
    } on FirebaseAuthException catch (e) {
      debugPrint("❌ [LOGIN] FirebaseAuthException : ${e.code}");
      MfaSessionHolder.instance.clear();
      if (mounted) {
        _showSnackBar(
          "Identifiants incorrects ou compte introuvable.",
          Colors.red,
        );
      }
    } catch (e) {
      debugPrint("❌ [LOGIN] Erreur critique : $e");
      MfaSessionHolder.instance.clear();
      if (mounted) {
        _showSnackBar(
          "Une erreur inattendue est survenue au niveau de la passerelle.",
          Colors.red,
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.symmetric(horizontal: 50, vertical: 20),
        duration: const Duration(seconds: 5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.enter): () => _connexionAdmin(),
        },
        child: FocusScope(
          autofocus: true,
          child: Row(
            children: [
              Container(
                width: 350,
                color: const Color(0xFF1E293B),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.shield_outlined, size: 80, color: Colors.white),
                    const SizedBox(height: 20),
                    const Text(
                      "EASYLOCATION HQ",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white10,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        "ADMIN SECURE ACCESS",
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 10,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Container(
                  color: Colors.white,
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(40.0),
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              "Identification",
                              style: TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              "Veuillez vous identifier pour accéder au tableau de bord.",
                              style: TextStyle(color: Colors.grey, fontSize: 16),
                            ),
                            const SizedBox(height: 40),
                            _buildTextField(
                              controller: _emailController,
                              label: "Email Professionnel",
                              icon: Icons.alternate_email,
                            ),
                            const SizedBox(height: 25),
                            _buildTextField(
                              controller: _passwordController,
                              label: "Mot de passe",
                              icon: Icons.key_outlined,
                              isPassword: true,
                            ),
                            const SizedBox(height: 15),
                            Row(
                              children: [
                                SizedBox(
                                  height: 24,
                                  width: 24,
                                  child: Checkbox(
                                    value: _rememberMe,
                                    activeColor: const Color(0xFF1E293B),
                                    onChanged: (val) =>
                                        setState(() => _rememberMe = val ?? false),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    "Se souvenir de l'adresse email",
                                    style: TextStyle(
                                      color: Colors.blueGrey,
                                      fontSize: 13,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 35),
                            SizedBox(
                              width: double.infinity,
                              height: 55,
                              child: ElevatedButton(
                                onPressed: _isLoading ? null : _connexionAdmin,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF1E293B),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  elevation: 0,
                                ),
                                child: _isLoading
                                    ? const SizedBox(
                                        height: 20,
                                        width: 20,
                                        child: CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text(
                                        "SE CONNECTER",
                                        style: TextStyle(fontWeight: FontWeight.bold),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool isPassword = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: Colors.blueGrey,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          obscureText: isPassword ? _obscurePassword : false,
          onSubmitted: (_) => _connexionAdmin(),
          decoration: InputDecoration(
            prefixIcon: Icon(icon, color: const Color(0xFF1E293B), size: 20),
            suffixIcon: isPassword
                ? IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off
                          : Icons.visibility,
                      size: 20,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  )
                : null,
            filled: true,
            fillColor: Colors.grey.shade50,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade200),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF1E293B), width: 1),
            ),
          ),
        ),
      ],
    );
  }
}
// lib/widgets/auth_wrapper.dart

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Importez vos pages nécessaires ici
import 'package:easylocation_mvp/screens/selection_role_page.dart';
import '../screens/profil_bailleur_page.dart';
import '../screens/profil_locataire_page.dart';
import '../screens/formulaire_de_mise_en_publication_page.dart';
import '../screens/onboarding_page.dart';
import '../providers/user_profile_provider.dart';
import '../providers/wallet_provider.dart';
import '../services/config_service.dart';
import '../services/version_policy_service.dart';
import '../widgets/update_prompt_dialog.dart';
import '../widgets/verrou_code_conduite.dart';

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  bool _hasEvaluatedUpdate = false;
  bool _isDialogShowing = false;

  static const List<String> _staffRoles = [
    'operations',
    'tech_support',
    'certificateur',
    'logistique',
    'admin',
    'super_admin',
  ];

  Future<bool> _checkIfFormWasInProgress() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('form_in_progress') ?? false;
  }

  bool _requiresConductLock(dynamic user) {
    final String role =
        (user?.activeRole ?? '').toString().toLowerCase().trim();
    return _staffRoles.contains(role) && user?.certification_conduite != true;
  }

  void _scheduleUpdateCheckIfNeeded(
    BuildContext context, {
    bool deferForConductLock = false,
  }) {
    if (kIsWeb || _hasEvaluatedUpdate || _isDialogShowing) return;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _hasEvaluatedUpdate || _isDialogShowing) return;

      final ConfigService configService = context.read<ConfigService>();
      final AppUpdateLevel level = configService.updateLevel;

      if (level == AppUpdateLevel.none) {
        _hasEvaluatedUpdate = true;
        return;
      }

      // Laisse la priorité au verrou code de conduite si la mise à jour n'est pas critique
      if (deferForConductLock && level != AppUpdateLevel.critical) {
        return;
      }

      _hasEvaluatedUpdate = true;
      _isDialogShowing = true;
      try {
        await UpdatePromptDialog.show(
          context: context,
          level: level,
          title: configService.versionPolicy.updateTitle,
          message: configService.versionPolicy.updateMessage,
        );
      } finally {
        if (mounted) {
          _isDialogShowing = false;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (!authSnapshot.hasData) {
          _scheduleUpdateCheckIfNeeded(context);
          return const OnboardingPage();
        }

        return Selector<UserProfileProvider, String>(
          selector: (_, provider) =>
              "${provider.userData?.uid ?? ''}-${provider.userData?.activeRole ?? ''}",
          builder: (context, combinedKey, child) {
            final profileProvider = context.read<UserProfileProvider>();
            final walletProvider = context.read<WalletProvider>();

            // Initialisation centralisée :
            // Si userData est null, on déclenche le chargement après le build.
            if (profileProvider.userData == null &&
                !profileProvider.isLoading) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                final user = FirebaseAuth.instance.currentUser;
                if (user != null) {
                  final uid = user.uid;
                  debugPrint(
                    "AuthWrapper: Initialisation centralisée des services pour UID : $uid",
                  );

                  // syncFCMToken est géré directement dans loadUser()
                  profileProvider.loadUser(uid);
                  walletProvider.listenToWallet(uid);
                }
              });

              return const Scaffold(
                body: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 15),
                      Text(
                        "Chargement de votre profil EasyLocation...",
                        style: TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              );
            }

            final user = profileProvider.userData!;
            final bool conductLockRequired = _requiresConductLock(user);

            _scheduleUpdateCheckIfNeeded(
              context,
              deferForConductLock: conductLockRequired,
            );

            // Gestion staff
            if (conductLockRequired) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted || _isDialogShowing) return;
                VerrouCodeConduite.afficherEngagement(context, user.uid);
              });
            }

            if (user.activeRole.isEmpty) return const SelectionRolePage();

            return FutureBuilder<bool>(
              future: _checkIfFormWasInProgress(),
              builder: (context, snapshot) {
                final formInProgress = snapshot.data ?? false;
                final String activeRole = user.activeRole.toLowerCase().trim();
                final List<dynamic> roles = user.roles ?? [];

                if (activeRole == 'bailleur') {
                  return formInProgress
                      ? const FormulaireDeMiseEnPublicationPage()
                      : const ProfilBailleurPage();
                }
                if (activeRole == 'locataire') {
                  return const ProfilLocatairePage();
                }

                final bool estBailleur = roles.contains('bailleur');
                final bool estLocataire = roles.contains('locataire');

                if (estBailleur && estLocataire) {
                  return const SelectionRolePage();
                }
                if (estBailleur) {
                  return formInProgress
                      ? const FormulaireDeMiseEnPublicationPage()
                      : const ProfilBailleurPage();
                }
                if (estLocataire) return const ProfilLocatairePage();

                return const SelectionRolePage();
              },
            );
          },
        );
      },
    );
  }
}

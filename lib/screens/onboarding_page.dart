import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:play_install_referrer/play_install_referrer.dart';
import '../widgets/widget_de_pied_de_page.dart';
import '../widgets/urban_social_proof_widget.dart';
import '../services/referral_service.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({Key? key}) : super(key: key);

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> with SingleTickerProviderStateMixin {
  late final AnimationController _animationController;
  late final Animation<double> _animation;
  
  bool _isLoadingReferral = true;
  ReferralData? _pendingReferral;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _animation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeIn,
    );
    _animationController.forward();

    // ── Lancer la récupération combinée (Play Store + Stockage local) ──
    _checkAndCapturePlayStoreReferrer();
  }

  /// Récupère le parrain depuis Google Play et le conserve localement.
  Future<void> _checkAndCapturePlayStoreReferrer() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Si une référence est déjà conservée dans l'application, on la garde.
      final existingReferral = await ReferralService.getPendingReferral();

      if (existingReferral != null) {
        debugPrint('✅ Parrain déjà conservé : ${existingReferral.type} / ${existingReferral.id}');
      } else {
        String? rawReferralString;

        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
          try {
            final details = await PlayInstallReferrer.installReferrer;
            rawReferralString = details.installReferrer;
          } on MissingPluginException {
            debugPrint(
              'ℹ️ [REFERRAL] play_install_referrer non enregistré sur ce build.',
            );
          } on PlatformException catch (e) {
            debugPrint(
              'ℹ️ [REFERRAL] Erreur plateforme referrer (${e.code}) : ${e.message}',
            );
          } catch (e) {
            debugPrint('ℹ️ [REFERRAL] Lecture referrer ignorée : $e');
          }
        } else {
          debugPrint(
            'ℹ️ [REFERRAL] Play Install Referrer ignoré (plateforme non-Android ou Web).',
          );
        }

        // 🔍 Journal de diagnostic 1 : État brut du referrer reçu
        debugPrint('[REFERRAL_DIAGNOSTIC] installReferrer=<$rawReferralString>');

        if (rawReferralString != null && rawReferralString.isNotEmpty) {
          var candidate = rawReferralString;

          // 🛠️ Décodage robuste de la chaîne du referrer
          try {
            candidate = Uri.decodeComponent(candidate);
          } catch (_) {}

          debugPrint('📥 [REFERRAL] Brut décodé : $candidate');

          Uri uri;
          if (candidate.contains('?')) {
            uri = Uri.parse('https://dummy.com?$candidate');
          } else {
            uri = Uri.parse('https://dummy.com/?$candidate');
          }

          ReferralData? referral;

          final refId = uri.queryParameters['ref_id'] ?? uri.queryParameters['partner'] ?? uri.queryParameters['user'];
          final refType = uri.queryParameters['ref_type'] ?? (uri.queryParameters.containsKey('partner') ? 'partner' : (uri.queryParameters.containsKey('user') ? 'user' : null));

          if (refId != null && refId.isNotEmpty) {
            if (refType == 'user' || refType == 'partner') {
              referral = ReferralData(
                type: refType!, // ✅ Correction apportée ici (assertion non-null !)
                id: refId,
              );
            } else {
              debugPrint('⚠️ Type de parrainage absent ou invalide : $refType');
            }
          }

          // Fallback sur le parseur générique du service
          referral ??= ReferralService.capturerReferral(uri);

          if (referral != null) {
            await ReferralService.savePendingReferral(referral);

            final saved = await ReferralService.getPendingReferral();

            if (saved != null &&
                saved.id == referral.id &&
                saved.type == referral.type) {
              await prefs.setBool('install_referrer_checked', true);
              debugPrint('✅ Parrainage récupéré et sauvegardé : ${saved.type} / ${saved.id}');
            }
          } else {
            debugPrint('⚠️ Aucun parrain valide dans le referrer : $rawReferralString');
            await prefs.remove('install_referrer_checked');
          }
        } else {
          debugPrint('⚠️ Google Play n’a retourné aucune référence de parrainage.');
          await prefs.remove('install_referrer_checked');
        }
      }
    } catch (e, stackTrace) {
      debugPrint('❌ Erreur de récupération du parrain : $e');
      debugPrint('$stackTrace');
    }

    final referral = await ReferralService.getPendingReferral();

    // 🔍 Journal de diagnostic 2 : État après tentative de sauvegarde
    debugPrint(
      '[REFERRAL_DIAGNOSTIC] referral sauvegardé='
      '${referral == null ? "null" : "${referral.type}:${referral.id}"}',
    );

    if (!mounted) return;

    setState(() {
      _pendingReferral = referral;
      _isLoadingReferral = false;
    });
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  void _navigateTo(BuildContext context, String routeName) {
    Navigator.of(context).pushNamed(routeName);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text("EasyLocation"),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: FadeTransition(
          opacity: _animation,
          child: Padding(
            padding: const EdgeInsets.only(left: 16.0),
            child: Image.asset(
              'assets/images/logo.png',
              height: 40,
              errorBuilder: (context, error, stackTrace) => const Icon(Icons.house),
            ),
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.person, color: theme.colorScheme.primary),
            onPressed: () => _navigateTo(context, '/connexion'),
            tooltip: 'Accéder à mon profil',
          ),
        ],
      ),
      body: FadeTransition(
        opacity: _animation,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 10.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      // --- Section Invitation / Parrainage ---
                      if (!_isLoadingReferral && _pendingReferral != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: theme.colorScheme.primary.withOpacity(0.3)),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.card_giftcard, color: theme.colorScheme.primary),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  "🎉 Vous avez été invité sur EasyLocation. Votre invitation a bien été prise en compte.",
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],

                      // --- Section 1: Bienvenue ---
                      Text(
                        "Bienvenue sur EasyLocation !",
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontSize: 20, 
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        "L'immobilier simplifié : trouvez votre futur chez-vous ou gérez vos locations en un clic.",
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: Colors.grey[700],
                        ),
                      ),
                      
                      const SizedBox(height: 25), 

                      const UrbanSocialProofWidget(),

                      const SizedBox(height: 25), 

                      // --- Section 2: Choix du Profil ---
                      Text(
                        "Comment souhaitez-vous utiliser l'application ?",
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 15),

                      OutlinedButton.icon(
                        onPressed: () => _navigateTo(context, '/inscription-locataire'),
                        icon: const Icon(Icons.person_search),
                        label: const Text(
                          'Je cherche un logement (Locataire)',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          side: BorderSide(color: theme.colorScheme.primary, width: 2),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        "Accédez à des milliers de maisons disponibles et réservez en ligne.",
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),

                      const SizedBox(height: 15),

                      OutlinedButton.icon(
                        onPressed: () => _navigateTo(context, '/inscription-bailleur'),
                        icon: const Icon(Icons.business_center),
                        label: const Text(
                          'Je propose un logement (Bailleur)',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          foregroundColor: theme.colorScheme.secondary,
                          side: BorderSide(color: theme.colorScheme.secondary, width: 2),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        "Publiez vos maisons et trouvez rapidement des locataires.",
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),

                      const SizedBox(height: 25), 

                      // --- Section 3: Connexion ---
                      const Divider(indent: 40, endIndent: 40),
                      const SizedBox(height: 15),
                      Text(
                        "Déjà inscrit ?",
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: () => _navigateTo(context, '/connexion'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: theme.colorScheme.primary,
                          foregroundColor: theme.colorScheme.onPrimary,
                          elevation: 2,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text(
                          'Se connecter à mon compte',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                      ),
                      
                      const SizedBox(height: 30), 
                    ],
                  ),
                ),
              ),
            ),
            const WidgetDePiedDePage(),
          ],
        ),
      ),
    );
  }
}
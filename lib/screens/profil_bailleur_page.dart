// lib/screens/profil_bailleur_page.dart

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';

// Importations des pages
import 'package:easylocation_mvp/screens/formulaire_de_mise_en_publication_page.dart';
import 'package:easylocation_mvp/screens/maisons_publiees_page.dart';
import 'package:easylocation_mvp/screens/gestion_proprietes_page.dart';
import 'package:easylocation_mvp/screens/mes_locataires_page.dart';
import 'package:easylocation_mvp/screens/suivi_locations_bailleur_page.dart';

// Importations des composants et services
import '../widgets/app_drawer.dart';
import '../widgets/entete_profil_widget.dart';
import '../widgets/activites_recentes_bailleur_widget.dart';
import '../widgets/wallet_status_card.dart';
import '../widgets/notification_bell_button.dart';
import '../providers/user_profile_provider.dart';
import '../providers/wallet_provider.dart';
import '../services/config_service.dart';
import '../models/user_model.dart';
import '../models/marketing_campaign_model.dart';
import '../widgets/card_parrainage.dart';
import '../widgets/espace_partenaire_widget.dart';
import '../widgets/marketing_campaign_carousel.dart';

// Importations des constantes globales
import 'package:easylocation_mvp/constants/all_constants.dart';

// NOUVEAUX WIDGETS SERVICES
import '../widgets/mes_commandes_services_widget.dart';
import 'package:easylocation_mvp/widgets/services_carousel_widget.dart';

class ProfilBailleurPage extends StatefulWidget {
  const ProfilBailleurPage({super.key});

  @override
  State<ProfilBailleurPage> createState() => _ProfilBailleurPageState();
}

class _ProfilBailleurPageState extends State<ProfilBailleurPage> {
  final PageController _pageController = PageController();
  int _currentIndex = 0;

  static const List<String> _titles = [
    'Accueil',
    'Mon espace',
    'Services',
    'Opportunités',
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onSelectTab(int index) {
    if (index == _currentIndex) return;
    setState(() => _currentIndex = index);
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _refreshProfileAndWallet(String uid) async {
    await Future.wait([
      context.read<UserProfileProvider>().loadUser(uid),
      context.read<WalletProvider>().refreshAll(uid),
    ]);
  }

  Future<void> _refreshWalletOnly(String uid) async {
    await context.read<WalletProvider>().refreshAll(uid);
  }

  @override
  Widget build(BuildContext context) {
    final User? currentUserFirebase = FirebaseAuth.instance.currentUser;

    if (currentUserFirebase == null) {
      return const Scaffold(
        body: Center(child: Text("Authentification requise...")),
      );
    }

    return Selector<UserProfileProvider, String>(
      selector: (_, provider) => provider.userData?.uid ?? "",
      builder: (context, uid, _) {
        final provider = context.read<UserProfileProvider>();
        final UserModel? userData = provider.userData;

        if (provider.isLoading || userData == null || uid.isEmpty) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        // Note : Le listener du Wallet est géré uniquement dans AuthWrapper.
        return Scaffold(
          backgroundColor: Colors.grey[50],
          drawer: const AppDrawer(),
          appBar: AppBar(
            title: Text(
              _titles[_currentIndex],
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
            ),
            backgroundColor: Colors.white,
            elevation: 0,
            iconTheme: const IconThemeData(color: Colors.black),
            centerTitle: true,
            actions: const [
              NotificationBellButton(),
            ],
          ),
          body: PageView(
            controller: _pageController,
            onPageChanged: (index) => setState(() => _currentIndex = index),
            children: [
              _AccueilBailleurTab(
                uid: uid,
                userData: userData,
                onRefresh: () => _refreshProfileAndWallet(uid),
              ),
              _MonEspaceBailleurTab(
                onRefresh: () => _refreshWalletOnly(uid),
              ),
              _ServicesBailleurTab(
                uid: uid,
                onRefresh: () => _refreshProfileAndWallet(uid),
              ),
              _OpportunitesBailleurTab(
                onRefresh: () => _refreshProfileAndWallet(uid),
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _currentIndex,
            onDestinationSelected: _onSelectTab,
            backgroundColor: Colors.white,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Accueil',
              ),
              NavigationDestination(
                icon: Icon(Icons.apartment_outlined),
                selectedIcon: Icon(Icons.apartment_rounded),
                label: 'Mon espace',
              ),
              NavigationDestination(
                icon: Icon(Icons.miscellaneous_services_outlined),
                selectedIcon: Icon(Icons.miscellaneous_services),
                label: 'Services',
              ),
              NavigationDestination(
                icon: Icon(Icons.card_giftcard_outlined),
                selectedIcon: Icon(Icons.card_giftcard_rounded),
                label: 'Opportunités',
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================================
// PAGE 1 : ACCUEIL
// ============================================================================
class _AccueilBailleurTab extends StatefulWidget {
  final String uid;
  final UserModel userData;
  final Future<void> Function() onRefresh;

  const _AccueilBailleurTab({
    required this.uid,
    required this.userData,
    required this.onRefresh,
  });

  @override
  State<_AccueilBailleurTab> createState() => _AccueilBailleurTabState();
}

class _AccueilBailleurTabState extends State<_AccueilBailleurTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EnteteProfilWidget(
              nom: widget.userData.nom,
              prenom: widget.userData.prenom,
              genre: widget.userData.genre,
              imageUrl: widget.userData.imageUrl,
              isVerified: widget.userData.isVerified,
              typeEspace: "Bailleur",
            ),
            const WalletStatusCard(),
            const SizedBox(height: 12),
            const MarketingCampaignCarousel(
              audience: CampaignAudience.bailleur,
              height: 142,
            ),
            const SizedBox(height: 20),
            _buildMainLargeButtons(context),
            const SizedBox(height: 24),
            ActivitesRecentesBailleurWidget(bailleurId: widget.uid),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildMainLargeButtons(BuildContext context) {
    return Column(
      children: [
        _buildFullWidthButton(
          context,
          label: "Ajouter une Propriété",
          icon: Icons.add_home_rounded,
          isPrimary: true,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => const FormulaireDeMiseEnPublicationPage(),
            ),
          ),
        ),
        const SizedBox(height: 12),
        _buildFullWidthButton(
          context,
          label: "Explorer EasyLocation",
          icon: Icons.explore_rounded,
          isPrimary: false,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => const MaisonsPublieesPage(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFullWidthButton(
    BuildContext context, {
    required String label,
    required IconData icon,
    required bool isPrimary,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: isPrimary
          ? ElevatedButton.icon(
              onPressed: onTap,
              icon: Icon(icon),
              label: Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.colorScheme.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 2,
              ),
            )
          : OutlinedButton.icon(
              onPressed: onTap,
              icon: Icon(icon),
              label: Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: theme.colorScheme.primary, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
    );
  }
}

// ============================================================================
// PAGE 2 : MON ESPACE
// ============================================================================
class _MonEspaceBailleurTab extends StatefulWidget {
  final Future<void> Function() onRefresh;

  const _MonEspaceBailleurTab({required this.onRefresh});

  @override
  State<_MonEspaceBailleurTab> createState() => _MonEspaceBailleurTabState();
}

class _MonEspaceBailleurTabState extends State<_MonEspaceBailleurTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _ActionTile(
                    title: "Mes Propriétés",
                    icon: Icons.house_siding_rounded,
                    color: Colors.blue,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => const GestionProprietesPage(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ActionTile(
                    title: "Suivi Rapports",
                    icon: Icons.assignment_outlined,
                    color: Colors.orange,
                    badgeCount: 0,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => const SuiviLocationsBailleurPage(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _ActionTile(
                    title: "Mes Locataires",
                    icon: Icons.people_alt_rounded,
                    color: Colors.indigo,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => const MesLocatairesPage(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(child: SizedBox()),
              ],
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// PAGE 3 : SERVICES
// ============================================================================
class _ServicesBailleurTab extends StatefulWidget {
  final String uid;
  final Future<void> Function() onRefresh;

  const _ServicesBailleurTab({
    required this.uid,
    required this.onRefresh,
  });

  @override
  State<_ServicesBailleurTab> createState() => _ServicesBailleurTabState();
}

class _ServicesBailleurTabState extends State<_ServicesBailleurTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MesCommandesServicesWidget(userId: widget.uid),
            const SizedBox(height: 24),
            const Text(
              "Nos services d'accompagnement",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              "Préparez vos maisons pour les futurs locataires",
              style: TextStyle(color: Colors.grey, fontSize: 13),
            ),
            const SizedBox(height: 12),
            const ServicesCarouselWidget(provenance: 'PROFIL_BAILLEUR'),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// PAGE 4 : OPPORTUNITÉS
// ============================================================================
class _OpportunitesBailleurTab extends StatefulWidget {
  final Future<void> Function() onRefresh;

  const _OpportunitesBailleurTab({required this.onRefresh});

  @override
  State<_OpportunitesBailleurTab> createState() =>
      _OpportunitesBailleurTabState();
}

class _OpportunitesBailleurTabState extends State<_OpportunitesBailleurTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final config = context.watch<ConfigService>();
    final double rewardRate = config.referralReferrerRate;
    final String formattedRate = rewardRate.toStringAsFixed(
      rewardRate.truncateToDouble() == rewardRate ? 0 : 1,
    );

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _ActionTile(
                    title: "Parrainage ($formattedRate%)",
                    icon: Icons.card_giftcard_rounded,
                    color: Colors.purple,
                    onTap: () {
                      showDialog(
                        context: context,
                        builder: (context) => Dialog(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 400),
                            child: const CardParrainage(),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ActionTile(
                    title: "Partenariat",
                    icon: Icons.handshake_rounded,
                    color: Colors.teal,
                    onTap: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (context) => const EspacePartenaireWidget(),
                      );
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final int badgeCount;
  final VoidCallback onTap;

  const _ActionTile({
    required this.title,
    required this.icon,
    required this.color,
    this.badgeCount = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
          border: Border.all(color: Colors.grey.shade100),
        ),
        child: Column(
          children: [
            Badge(
              label: badgeCount > 0 ? Text(badgeCount.toString()) : null,
              isLabelVisible: badgeCount > 0,
              child: Icon(icon, size: 28, color: color),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
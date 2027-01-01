// lib/screens/profil_locataire_page.dart

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'dart:async';

// Importations des services et providers
import '../providers/user_profile_provider.dart';
import '../providers/contract_provider.dart';
import '../providers/wallet_provider.dart';
import '../services/config_service.dart';

// Importations des modèles
import '../models/marketing_campaign_model.dart';

// Importations des widgets
import '../widgets/section_alertes_widget.dart';
import '../widgets/section_recommandations_widget.dart';
import '../widgets/entete_profil_widget.dart';
import '../widgets/app_drawer.dart';
import '../widgets/wallet_status_card.dart';
import '../widgets/notification_bell_button.dart';
import '../widgets/card_parrainage.dart';
import '../widgets/espace_partenaire_widget.dart';
import '../widgets/marketing_campaign_carousel.dart';
import '../widgets/decision_visite_banner.dart';

// Widgets services
import '../widgets/mes_commandes_services_widget.dart';
import 'package:easylocation_mvp/widgets/services_carousel_widget.dart';

// Importations des pages
import 'package:easylocation_mvp/screens/maisons_publiees_page.dart';
import 'package:easylocation_mvp/screens/ma_location_page.dart';
import 'mes_favoris_page.dart';
import 'historique_locataire_page.dart';
import 'mes_factures_page.dart';

class ProfilLocatairePage extends StatefulWidget {
  const ProfilLocatairePage({super.key});

  @override
  State<ProfilLocatairePage> createState() => _ProfilLocatairePageState();
}

class _ProfilLocatairePageState extends State<ProfilLocatairePage> {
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

  Future<void> _refreshProfileAndContracts(String uid) async {
    final contractProv = context.read<ContractProvider>();
    final config = context.read<ConfigService>();

    await Future.wait([
      context.read<UserProfileProvider>().loadUser(uid),
      context.read<WalletProvider>().refreshAll(uid),
    ]);

    if (contractProv.activeContract != null) {
      await contractProv.checkAndGenerateInvoice(
        uid,
        contractProv.activeContract,
        config,
      );
    }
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
        final userData = provider.userData;

        if (provider.isLoading || userData == null || uid.isEmpty) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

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
              _AccueilTab(
                uid: uid,
                userData: userData,
                onRefresh: () => _refreshProfileAndContracts(uid),
                onOpenServicesTab: () => _onSelectTab(2),
              ),
              _MonEspaceTab(
                onRefresh: () => _refreshWalletOnly(uid),
              ),
              _ServicesTab(
                uid: uid,
                onRefresh: () => _refreshProfileAndContracts(uid),
              ),
              _OpportunitesTab(
                onRefresh: () => _refreshProfileAndContracts(uid),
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
                icon: Icon(Icons.vpn_key_outlined),
                selectedIcon: Icon(Icons.vpn_key_rounded),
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
class _AccueilTab extends StatefulWidget {
  final String uid;
  final dynamic userData;
  final Future<void> Function() onRefresh;
  final VoidCallback onOpenServicesTab;

  const _AccueilTab({
    required this.uid,
    required this.userData,
    required this.onRefresh,
    required this.onOpenServicesTab,
  });

  @override
  State<_AccueilTab> createState() => _AccueilTabState();
}

class _AccueilTabState extends State<_AccueilTab>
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
              typeEspace: "Locataire",
            ),
            const SizedBox(height: 12),
            const WalletStatusCard(),
            const SizedBox(height: 12),
            _buildFakeSearchBar(context),
            DecisionVisiteBanner(uid: widget.uid),
            const SizedBox(height: 16),
            const MarketingCampaignCarousel(
              audience: CampaignAudience.locataire,
              height: 142,
            ),
            const SizedBox(height: 24),
            SectionAlertesWidget(userId: widget.uid),
            const SizedBox(height: 24),
            _buildRecommandationsHeader(context),
            const SizedBox(height: 8),
            SectionRecommandationsWidget(userId: widget.uid),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildRecommandationsHeader(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Text(
          "Pour vous",
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => const MaisonsPublieesPage(),
            ),
          ),
          child: const Text(
            "Voir tout",
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  Widget _buildFakeSearchBar(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => const MaisonsPublieesPage(),
        ),
      ),
      child: Container(
        height: 65,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(40),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 15,
              offset: const Offset(0, 5),
            ),
          ],
          border: Border.all(color: Colors.grey.shade100),
        ),
        child: Row(
          children: [
            const Icon(Icons.search, color: Colors.pink, size: 28),
            const SizedBox(width: 15),
            const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Où voulez-vous loger ?",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                Text(
                  "Province • Ville • Commune • Budget",
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: const Icon(Icons.tune, size: 20, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// PAGE 2 : MON ESPACE
// ============================================================================
class _MonEspaceTab extends StatefulWidget {
  final Future<void> Function() onRefresh;

  const _MonEspaceTab({required this.onRefresh});

  @override
  State<_MonEspaceTab> createState() => _MonEspaceTabState();
}

class _MonEspaceTabState extends State<_MonEspaceTab>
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
                    title: "Ma Location",
                    icon: Icons.vpn_key_rounded,
                    color: Colors.orange,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => const MaLocationPage(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ActionTile(
                    title: "Factures",
                    icon: Icons.receipt_long_rounded,
                    color: Colors.blue,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => const MesFacturesPage(),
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
                    title: "Favoris",
                    icon: Icons.favorite_rounded,
                    color: Colors.pink,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => const MesFavorisPage(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ActionTile(
                    title: "Historique",
                    icon: Icons.history_rounded,
                    color: Colors.blueGrey,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => const HistoriqueLocatairePage(),
                      ),
                    ),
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

// ============================================================================
// PAGE 3 : SERVICES
// ============================================================================
class _ServicesTab extends StatefulWidget {
  final String uid;
  final Future<void> Function() onRefresh;

  const _ServicesTab({
    required this.uid,
    required this.onRefresh,
  });

  @override
  State<_ServicesTab> createState() => _ServicesTabState();
}

class _ServicesTabState extends State<_ServicesTab>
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
              "Besoin d'aide ou d'un service pour votre logement ?",
              style: TextStyle(color: Colors.grey, fontSize: 13),
            ),
            const SizedBox(height: 12),
            const ServicesCarouselWidget(provenance: 'DASHBOARD_LOCATAIRE'),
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
class _OpportunitesTab extends StatefulWidget {
  final Future<void> Function() onRefresh;

  const _OpportunitesTab({required this.onRefresh});

  @override
  State<_OpportunitesTab> createState() => _OpportunitesTabState();
}

class _OpportunitesTabState extends State<_OpportunitesTab>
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
  final VoidCallback onTap;

  const _ActionTile({
    required this.title,
    required this.icon,
    required this.color,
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
        ),
        child: Column(
          children: [
            Icon(icon, size: 28, color: color),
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
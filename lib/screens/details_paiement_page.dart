// lib/screens/details_paiement_page.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../providers/user_profile_provider.dart';
import '../providers/booking_timer_provider.dart';
import '../models/formulaire_publication_model.dart';
import '../models/facture_model.dart';
import '../services/calculateur_expertise.dart';
import '../services/config_service.dart';
import '../services/property_service.dart';
import '../utils/ui_utils.dart';
import '../utils/financial_utils.dart';
import '../widgets/garantie_bailleur_banner_widget.dart';
import 'page_facture.dart';

class DetailsPaiementPage extends StatefulWidget {
  final FormulairePublicationModel propriete;
  final OffrePack offre;
  final double? partLocataire;
  final bool avanceBailleurActive;
  final double? tauxRemiseLocatairePct;

  const DetailsPaiementPage({
    super.key,
    required this.propriete,
    required this.offre,
    this.partLocataire,
    this.avanceBailleurActive = false,
    this.tauxRemiseLocatairePct,
  });

  @override
  State<DetailsPaiementPage> createState() => _DetailsPaiementPageState();
}

class _DetailsPaiementPageState extends State<DetailsPaiementPage> {
  bool useWallet = true;
  bool usePoints = false;
  bool _dialogShown = false;
  bool _commissionBailleurOfferte = false;
  late bool _avanceBailleurActive;

  Future<Map<String, dynamic>>? _walletFuture;
  String? _walletUid;

  @override
  void initState() {
    super.initState();
    _avanceBailleurActive = widget.avanceBailleurActive;
  }

  // Récupération détaillée du wallet avec garde-fou sur l'expiration du bonus
  Future<Map<String, dynamic>> _fetchWalletDetails(String uid) async {
    try {
      final doc =
          await FirebaseFirestore.instance.collection('wallets').doc(uid).get();
      if (doc.exists && doc.data() != null) {
        final data = doc.data() as Map<String, dynamic>;

        double balance = (data['balance'] as num? ?? 0.0).toDouble();
        double cashback = (data['cashback_balance'] as num? ?? 0.0).toDouble();
        double commission =
            (data['commission_balance'] as num? ?? 0.0).toDouble();

        // --- GESTION DE L'EXPIRATION DU BONUS ---
        double bonus = (data['bonusBalance'] as num? ?? 0.0).toDouble();
        DateTime? expiry;
        if (data['bonusExpiryDate'] is Timestamp) {
          expiry = (data['bonusExpiryDate'] as Timestamp).toDate();
        }

        // Si la date d'expiration est dépassée, on force le bonus à 0.0 pour les calculs
        if (expiry != null && DateTime.now().isAfter(expiry)) {
          bonus = 0.0;
        }
        // ----------------------------------------

        return {
          'balanceCents': FinancialHelper.toCents(balance),
          'promosCents': FinancialHelper.toCents(cashback + bonus + commission),
        };
      }
    } catch (e) {
      debugPrint("Erreur récupération wallet: $e");
    }
    return {'balanceCents': 0, 'promosCents': 0};
  }

  void _ensureWalletFuture(String uid) {
    if (_walletFuture == null || _walletUid != uid) {
      _walletUid = uid;
      _walletFuture = _fetchWalletDetails(uid);
    }
  }

  void _handleTimeout(BuildContext context) {
    if (!mounted || _dialogShown) return;
    _dialogShown = true;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text(
          "Session expirée",
          style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          "Désolé, le temps imparti pour votre réservation est écoulé. La maison a été libérée.",
        ),
        actions: [
          TextButton(
            onPressed: () {
              context.read<BookingTimerProvider>().stopAndReset();
              Navigator.of(context).popUntil((route) => route.isFirst);
            },
            child: const Text(
              "RETOUR À L'ACCUEIL",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userProvider = Provider.of<UserProfileProvider>(context);
    final userData = userProvider.userData;
    final timerProvider = context.watch<BookingTimerProvider>();

    if (timerProvider.isExpired) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleTimeout(context));
    }

    if (userData == null) {
      return const Scaffold(
        body: Center(child: Text("Utilisateur non connecté")),
      );
    }

    _ensureWalletFuture(userData.uid);

    return FutureBuilder<Map<String, dynamic>>(
      future: _walletFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Scaffold(
            backgroundColor: Color(0xFFF8F9FA),
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final walletData = snapshot.data ?? {'balanceCents': 0, 'promosCents': 0};
        return _buildPaymentUI(
          userData,
          walletData['balanceCents'] as int,
          walletData['promosCents'] as int,
        );
      },
    );
  }

  Widget _buildPaymentUI(var userData, int soldeBalanceCents, int soldeBonusCents) {
    final configService = Provider.of<ConfigService>(context, listen: false);
    final bool optionAvanceDisponible =
        configService.isAdvanceBailleurEnabled && !_commissionBailleurOfferte;
    final bool avanceEffectiveActive =
        optionAvanceDisponible && _avanceBailleurActive;
    final double comBailleurEffectif =
        _commissionBailleurOfferte ? 0.0 : widget.offre.comBailleur;
    final double tauxRemiseEffectif = avanceEffectiveActive
        ? ((widget.tauxRemiseLocatairePct != null &&
                widget.tauxRemiseLocatairePct! > 0)
            ? widget.tauxRemiseLocatairePct!
            : configService.tauxRemiseAvanceBailleurPct)
        : 0.0;

    final calcul = CalculateurExpertise.calculerFacture(
      prixLoyer: widget.propriete.price ?? 0.0,
      comLocataire: widget.offre.comLocataire,
      comBailleur: comBailleurEffectif,
      soldeBalanceCents: soldeBalanceCents,
      soldeBonusCents: soldeBonusCents,
      pointsLoyalty: userData.pointsLoyalty ?? 0,
      moisGarantie: widget.propriete.garantieMinimale ?? 3,
      useWallet: useWallet,
      usePoints: usePoints,
      isLoyaltyActive: configService.isLoyaltyActive,
      config: configService,
      avanceBailleurActive: avanceEffectiveActive,
      tauxRemiseLocatairePct: tauxRemiseEffectif,
    );

    final int totalWalletCents = soldeBalanceCents + soldeBonusCents;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: const Text(
          "Finaliser la réservation",
          style: TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GarantieBailleurBannerWidget(
                propertyId: widget.propriete.id,
                onResolved: (isOfferte) {
                  if (_commissionBailleurOfferte != isOfferte && mounted) {
                    setState(() => _commissionBailleurOfferte = isOfferte);
                  }
                },
              ),
              _buildMiniCard([
                if (optionAvanceDisponible) ...[
                  SwitchListTile(
                    value: avanceEffectiveActive,
                    activeColor: widget.offre.color,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      "Avancer la commission bailleur (optionnel)",
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      avanceEffectiveActive
                          ? "Remise -${tauxRemiseEffectif.toStringAsFixed(0)}% appliquée (-${UIUtils.formatCents(calcul.remiseLocataire)} \$)"
                          : "Débloquez -${configService.tauxRemiseAvanceBailleurPct.toStringAsFixed(0)}% sur vos frais de service",
                      style: const TextStyle(fontSize: 11),
                    ),
                    onChanged: (val) =>
                        setState(() => _avanceBailleurActive = val),
                  ),
                  const Divider(),
                ],
                _buildRow(
                  "Frais de service locataire",
                  "${UIUtils.formatCents(calcul.partLocataireBrute)} \$",
                ),
                if (avanceEffectiveActive) ...[
                  _buildRow(
                    "Remise avance (-${tauxRemiseEffectif.toStringAsFixed(0)}%)",
                    "- ${UIUtils.formatCents(calcul.remiseLocataire)} \$",
                    color: Colors.green.shade800,
                  ),
                  _buildRow(
                    "Avance commission bailleur",
                    "+ ${UIUtils.formatCents(calcul.avanceBailleurAppliquee)} \$",
                  ),
                ],
                _buildRow(
                  "Total facturé",
                  "${UIUtils.formatCents(calcul.totalCommission)} \$",
                  isPrimary: true,
                ),
                if (configService.isLoyaltyActive &&
                    (userData.pointsLoyalty ?? 0) > 0) ...[
                  const SizedBox(height: 8),
                  SwitchListTile(
                    value: usePoints,
                    activeColor: Colors.orange,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      "Utiliser mes ${userData.pointsLoyalty} pts",
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onChanged: (val) => setState(() => usePoints = val),
                  ),
                ],
                if (totalWalletCents > 0) ...[
                  const SizedBox(height: 8),
                  SwitchListTile(
                    value: useWallet,
                    activeColor: Colors.green,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      "Paiement Wallet",
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      "Applique ${UIUtils.formatCents(calcul.montantWalletApplique)} \$",
                      style: const TextStyle(fontSize: 11),
                    ),
                    onChanged: (val) => setState(() => useWallet = val),
                  ),
                ],
                const Divider(),
                _buildRow(
                  "Net à payer",
                  "${UIUtils.formatCents(calcul.resteAPayer)} \$",
                  isPrimary: true,
                  color: calcul.resteAPayer == 0
                      ? Colors.green
                      : widget.offre.color,
                ),
              ]),
              const SizedBox(height: 20),
              _buildInfoBailleur(
                resteBailleurCents: calcul.resteAPayerBailleur,
                avanceActive: avanceEffectiveActive,
                partBailleurDueCents:
                    _commissionBailleurOfferte ? 0 : calcul.partBailleurDue,
                commissionOfferte: _commissionBailleurOfferte,
              ),
              const SizedBox(height: 40),
              _buildBoutonValidation(context, calcul),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBoutonValidation(BuildContext context, CalculPaiement calcul) {
    return SizedBox(
      width: double.infinity,
      height: 62,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor:
              calcul.resteAPayer == 0 ? Colors.green : widget.offre.color,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        onPressed: () => _procederAuVerrouillage(context, calcul),
        child: Text(
          calcul.resteAPayer == 0
              ? "CONFIRMER LA RÉSERVATION"
              : "CONFIRMER ET PAYER",
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Future<void> _procederAuVerrouillage(
      BuildContext context, CalculPaiement calcul) async {
    final propertyId = widget.propriete.id;
    if (propertyId == null) return;

    final userProvider = context.read<UserProfileProvider>();
    final timerProvider = context.read<BookingTimerProvider>();
    final configService = context.read<ConfigService>();
    final userData = userProvider.userData!;

    final bool optionAvanceDisponible =
        configService.isAdvanceBailleurEnabled && !_commissionBailleurOfferte;
    final bool avanceEffectiveActive =
        optionAvanceDisponible && _avanceBailleurActive;
    final double tauxRemiseEffectif = avanceEffectiveActive
        ? ((widget.tauxRemiseLocatairePct != null &&
                widget.tauxRemiseLocatairePct! > 0)
            ? widget.tauxRemiseLocatairePct!
            : configService.tauxRemiseAvanceBailleurPct)
        : 0.0;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final int lockTimestamp = await PropertyService()
          .verrouillerTemporairement(propertyId, userData.uid);
      timerProvider.startTimer(propertyId, lockTimestamp, null);

      // --- Calcul de la garantie ---
      final int nbMoisGarantie = widget.propriete.garantieMinimale ?? 3;
      final double prixLoyer = widget.propriete.price ?? 0.0;
      final double totalGarantie = prixLoyer * nbMoisGarantie;

      final nouvelleFacture = FactureModel(
        propertyId: propertyId,
        clientId: userData.uid,
        nomClient: "${userData.prenom} ${userData.nom}",
        telClient: userData.telephone ?? "",
        refMaison: widget.propriete.referenceUnique ?? '',
        loyer: widget.propriete.price ?? 0.0,

        // Nouveaux champs pour la traçabilité financière
        nbMoisGarantie: nbMoisGarantie,
        montantGarantieTotal: totalGarantie,

        // Localisation
        province: widget.propriete.province,
        ville: widget.propriete.ville,
        commune: widget.propriete.commune,

        // Mapping bailleur et éligibilité
        nomBailleur:
            "${widget.propriete.prenomProprietaire} ${widget.propriete.nomProprietaire}",
        telBailleur:
            widget.propriete.telephoneProprietaire ?? "Non renseigné",

        // Mapping spécifique pour la logique de promotion
        categorieBien: widget.propriete.typeBien,
        categorieEligible: widget.propriete.typeBien,
        typeService: "LOCATION",
        serviceEligible: "LOCATION",

        nomOffre: widget.offre.titre,
        comLocatairePercent: widget.offre.comLocataire,
        comBailleurPercent:
            _commissionBailleurOfferte ? 0.0 : widget.offre.comBailleur,

        // Part locataire nette (après remise si Option B) convertie en dollars
        partLocataire: FinancialHelper.fromCents(calcul.partLocataire),

        montantWallet: FinancialHelper.fromCents(calcul.montantWalletApplique),
        montantExterne: FinancialHelper.fromCents(calcul.resteAPayer),
        montantCashback:
            usePoints ? (userData.pointsLoyalty ?? 0).toDouble() : 0.0,
        totalNetUSD: FinancialHelper.fromCents(calcul.totalCommission),

        // Champs Option A / Option B alignés avec FactureModel
        avanceBailleurActive:
            _commissionBailleurOfferte ? false : avanceEffectiveActive,
        tauxRemiseLocatairePct: _commissionBailleurOfferte
            ? 0.0
            : (avanceEffectiveActive ? tauxRemiseEffectif : 0.0),
        remiseLocataireUSD: _commissionBailleurOfferte
            ? 0.0
            : FinancialHelper.fromCents(calcul.remiseLocataire),
        avanceBailleurUSD: _commissionBailleurOfferte
            ? 0.0
            : FinancialHelper.fromCents(calcul.avanceBailleurAppliquee),
        partBailleurDueUSD: _commissionBailleurOfferte
            ? 0.0
            : FinancialHelper.fromCents(calcul.partBailleurDue),
      );

      // 2. Navigation directe vers la page de facture (tunnel court)
      if (context.mounted) {
        Navigator.pop(context); // Ferme le loader
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => FacturePage(
              facture: nouvelleFacture,
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.pop(context);
        UIUtils.showSnackBar(context, "Erreur: $e", isError: true);
      }
    }
  }

  Widget _buildInfoBailleur({
    required int resteBailleurCents,
    required bool avanceActive,
    required int partBailleurDueCents,
    required bool commissionOfferte,
  }) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.green.shade50,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          commissionOfferte
              ? "Le jour de la remise des clés, vous verserez ${UIUtils.formatCents(resteBailleurCents)} \$ au bailleur. Sa commission est offerte (0 \$)."
              : avanceActive
                  ? "Le jour de la remise des clés, vous ne verserez que ${UIUtils.formatCents(resteBailleurCents)} \$ au bailleur (avance déjà déduite)."
                  : "Le jour de la remise des clés, vous verserez ${UIUtils.formatCents(resteBailleurCents)} \$ au bailleur. Sa commission (${UIUtils.formatCents(partBailleurDueCents)} \$) reste à régler côté bailleur.",
          style: TextStyle(fontSize: 11, color: Colors.green.shade900),
        ),
      );

  Widget _buildMiniCard(List<Widget> children) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10)],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: children),
          ),
        ),
      );

  Widget _buildRow(
    String label,
    String value, {
    bool isPrimary = false,
    Color? color,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isPrimary ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      );
}
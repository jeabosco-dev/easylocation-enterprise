// lib/screens/rapport_expertise_page.dart
import 'package:flutter/material.dart';
import 'package:percent_indicator/percent_indicator.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

// ✅ Imports des utilitaires et services
import '../utils/ui_utils.dart';
import '../utils/financial_utils.dart';
import '../services/calculateur_expertise.dart';
import '../services/config_service.dart';
import '../models/formulaire_publication_model.dart';
import '../models/property_model.dart';
import '../widgets/bouton_action_principale_louer.dart';
import '../widgets/reference_badge_widget.dart';
import '../widgets/garantie_bailleur_banner_widget.dart';
import 'details_paiement_page.dart';

class RapportExpertisePage extends StatefulWidget {
  final FormulairePublicationModel propriete;

  const RapportExpertisePage({
    super.key,
    required this.propriete,
  });

  @override
  State<RapportExpertisePage> createState() => _RapportExpertisePageState();
}

class _RapportExpertisePageState extends State<RapportExpertisePage> {
  final String userId =
      FirebaseAuth.instance.currentUser?.uid ??
      "guest_${DateTime.now().millisecondsSinceEpoch}";

  // Initialisé une seule fois depuis ConfigService (backoffice) si nécessaire.
  bool _avanceBailleurActive = false;
  bool _initializedDefaultOption = false;
  bool _commissionBailleurOfferte = false;

  @override
  void initState() {
    super.initState();
    _updateActiveStatus(true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedDefaultOption) {
      final config = Provider.of<ConfigService>(context, listen: false);
      _avanceBailleurActive = config.isAdvanceBailleurEnabled
          ? config.isAdvanceBailleurActiveDefault
          : false;
      _initializedDefaultOption = true;
    }
  }

  @override
  void dispose() {
    _updateActiveStatus(false);
    super.dispose();
  }

  void _updateActiveStatus(bool isEntering) {
    if (widget.propriete.id == null) return;

    DocumentReference docRef = FirebaseFirestore.instance
        .collection('status_activite')
        .doc(widget.propriete.id);

    if (isEntering) {
      docRef.set({
        'consultants_ids': FieldValue.arrayUnion([userId]),
        'last_update': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } else {
      docRef.set({
        'consultants_ids': FieldValue.arrayRemove([userId]),
        'last_update': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
  }

  _ResumeFinancierOptionnel _calculerResume({
    required BuildContext context,
    required OffrePack offre,
    required bool avanceEffectiveActive,
    required double tauxRemisePct,
    required bool commissionBailleurOfferte,
  }) {
    final config = Provider.of<ConfigService>(context, listen: false);
    final int moisGarantie = widget.propriete.garantieMinimale ?? 3;
    final double prixLoyer = widget.propriete.price ?? 0.0;
    final double comBailleurEffectif =
        commissionBailleurOfferte ? 0.0 : offre.comBailleur;

    final calcul = CalculateurExpertise.calculerFacture(
      prixLoyer: prixLoyer,
      comLocataire: offre.comLocataire,
      comBailleur: comBailleurEffectif,
      soldeBalanceCents: 0,
      soldeBonusCents: 0,
      pointsLoyalty: 0,
      moisGarantie: moisGarantie,
      useWallet: false,
      usePoints: false,
      isLoyaltyActive: false,
      config: config,
      avanceBailleurActive: avanceEffectiveActive,
      tauxRemiseLocatairePct: avanceEffectiveActive ? tauxRemisePct : 0.0,
    );

    final int partLocBruteCents = calcul.partLocataireBrute;
    final int remiseCents = calcul.remiseLocataire;
    final int partLocNetteCents = calcul.partLocataire;
    final int avanceBailleurCents = calcul.avanceBailleurAppliquee;

    return _ResumeFinancierOptionnel(
      moisGarantie: moisGarantie,
      partLocBruteCents: partLocBruteCents,
      remiseCents: remiseCents,
      partLocNetteCents: partLocNetteCents,
      avanceBailleurCents: avanceBailleurCents,
      partBailRestanteBailleurCents:
          commissionBailleurOfferte ? 0 : calcul.partBailleurDue,
      totalAReglerIciCents: calcul.totalCommission,
      garantieTotaleCents: calcul.garantieTotale,
      resteAPayerBailleurCents: calcul.resteAPayerBailleur,
    );
  }

  @override
  Widget build(BuildContext context) {
    final configService = Provider.of<ConfigService>(context);
    final Map<String, dynamic> tauxConfig = configService.tauxExpertise;
    final String companyName = configService.companyInfo['name'] ?? "EasyLocation";
    final int delaiGarantie = configService.delaiGarantieBailleurJours > 0
        ? configService.delaiGarantieBailleurJours
        : 60;

    final bool optionAvanceDisponible =
        configService.isAdvanceBailleurEnabled && !_commissionBailleurOfferte;
    final bool avanceEffectiveActive =
        optionAvanceDisponible && _avanceBailleurActive;
    final double tauxRemisePct =
        optionAvanceDisponible ? configService.tauxRemiseAvanceBailleurPct : 0.0;

    final propertyTemporaire = Property.fromMap(
      widget.propriete.toMap(
        mainImageUrl: widget.propriete.mainImage?.url ?? '',
        chambresImageUrls: widget.propriete.chambresImages
            .where((e) => e.url != null)
            .map((e) => e.url!)
            .toList(),
        specificImageUrls: widget.propriete.specificImages.map(
          (key, value) => MapEntry(key, value.url ?? ''),
        ),
      ),
      widget.propriete.id ?? 'temp_id',
    );

    final int scoreMax = CalculateurExpertise.calculerScoreMax();
    final int scoreCalcule = CalculateurExpertise.calculerScore(propertyTemporaire);
    final OffrePack offre = CalculateurExpertise.obtenirOffre(
      scoreCalcule,
      scoreMax,
      config: tauxConfig,
    );

    final resume = _calculerResume(
      context: context,
      offre: offre,
      avanceEffectiveActive: avanceEffectiveActive,
      tauxRemisePct: tauxRemisePct,
      commissionBailleurOfferte: _commissionBailleurOfferte,
    );

    return Scaffold(
      backgroundColor: Colors.white,
      body: CustomScrollView(
        slivers: [
          _buildSliverAppBar(propertyTemporaire),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 20.0),
              child: Column(
                children: [
                  _buildHeaderExpertise(scoreCalcule, scoreMax, offre),
                  const SizedBox(height: 15),
                  _buildLiveActivity(widget.propriete.id ?? ''),
                  const SizedBox(height: 25),
                  _buildGarantiesConfiance(),
                  const SizedBox(height: 30),
                  _buildPointsForts(widget.propriete),
                  const SizedBox(height: 30),
                  _buildSectionFinanciere(
                    context,
                    offre,
                    companyName,
                    delaiGarantie,
                    resume,
                    optionAvanceDisponible,
                    avanceEffectiveActive,
                    tauxRemisePct,
                  ),
                  const SizedBox(height: 30),
                  _buildNoteAccompagnement(companyName),
                  _buildSurpriseTeasing(offre),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomAction(
        context,
        offre,
        resume,
        avanceEffectiveActive,
        tauxRemisePct,
      ),
    );
  }

  Widget _buildSliverAppBar(Property property) {
    return SliverAppBar(
      expandedHeight: 220,
      pinned: true,
      backgroundColor: Colors.white,
      elevation: 0,
      flexibleSpace: FlexibleSpaceBar(
        centerTitle: true,
        title: ReferenceBadgeWidget(reference: property.referenceUnique),
        background: _buildImageHeader(),
      ),
    );
  }

  Widget _buildSelecteurOptionAvance(
    OffrePack offre,
    bool avanceEffectiveActive,
    double tauxRemisePct,
    String montantRemiseFormate,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amber.shade300),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Avancer la commission bailleur (optionnel)",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  avanceEffectiveActive
                      ? "Remise ${tauxRemisePct.toStringAsFixed(0)}% appliquée (-$montantRemiseFormate\$)"
                      : "Économisez ${tauxRemisePct.toStringAsFixed(0)}% sur vos frais de service (-$montantRemiseFormate\$)",
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade800),
                ),
              ],
            ),
          ),
          Switch(
            value: avanceEffectiveActive,
            activeColor: offre.color,
            onChanged: (val) {
              setState(() => _avanceBailleurActive = val);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSectionFinanciere(
    BuildContext context,
    OffrePack offre,
    String companyName,
    int delaiGarantie,
    _ResumeFinancierOptionnel resume,
    bool optionAvanceDisponible,
    bool avanceEffectiveActive,
    double tauxRemisePct,
  ) {
    final int remisePotentielleCents =
        (resume.partLocBruteCents * (tauxRemisePct / 100.0)).round();
    final String montantRemiseFormate = UIUtils.formatCents(
      avanceEffectiveActive ? resume.remiseCents : remisePotentielleCents,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "DÉTAILS DE VOTRE RÉSERVATION",
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, letterSpacing: 1.1),
        ),
        const SizedBox(height: 12),
        GarantieBailleurBannerWidget(
          propertyId: widget.propriete.id,
          onResolved: (isOfferte) {
            if (_commissionBailleurOfferte != isOfferte && mounted) {
              setState(() => _commissionBailleurOfferte = isOfferte);
            }
          },
        ),
        if (optionAvanceDisponible) ...[
          _buildSelecteurOptionAvance(
            offre,
            avanceEffectiveActive,
            tauxRemisePct,
            montantRemiseFormate,
          ),
          const SizedBox(height: 15),
        ],
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.grey.shade50,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            children: [
              _ligneCalcul(
                "Loyer mensuel",
                "${UIUtils.formatPrice(widget.propriete.price ?? 0.0)}\$",
              ),
              const Divider(),
              _ligneCalcul(
                "Frais de service (${offre.comLocataire}% du 1er mois)",
                "+ ${UIUtils.formatCents(resume.partLocBruteCents)}\$",
              ),
              if (avanceEffectiveActive) ...[
                _ligneCalcul(
                  "Remise fidélité avance (-${tauxRemisePct.toStringAsFixed(0)}%)",
                  "- ${UIUtils.formatCents(resume.remiseCents)}\$",
                  color: Colors.green.shade800,
                ),
                _ligneCalcul(
                  "Frais de service nets",
                  "+ ${UIUtils.formatCents(resume.partLocNetteCents)}\$",
                  isBold: true,
                ),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  "Expertise technique et transport offerts par $companyName",
                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                ),
              ),
              const SizedBox(height: 12),
              if (_commissionBailleurOfferte) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  margin: const EdgeInsets.only(top: 5),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.green.shade200),
                  ),
                  child: Text(
                    "Nous faisons louer la maison en moins de $delaiGarantie jours. Au-delà de ce délai, nous la faisons louer sans que le bailleur paie de frais de service.",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.35,
                      color: Colors.green.shade900,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ] else if (avanceEffectiveActive) ...[
                _ligneCalcul(
                  "Avance sur Garantie Locative (${offre.comBailleur}%)",
                  "+ ${UIUtils.formatCents(resume.avanceBailleurCents)}\$",
                ),
                Container(
                  padding: const EdgeInsets.all(8),
                  margin: const EdgeInsets.only(top: 5),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    "Vous avancez la commission du bailleur (${UIUtils.formatCents(resume.avanceBailleurCents)}\$) et profitez d'une remise sur vos frais. Ce montant est déduit de votre garantie à la remise des clés.",
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.blue.shade900,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(8),
                  margin: const EdgeInsets.only(top: 5),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    optionAvanceDisponible
                        ? "Vous réglez uniquement vos frais de service. Activez l'option ci-dessus pour économiser $montantRemiseFormate\$."
                        : "Vous réglez uniquement vos frais de service.",
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey.shade800,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      "TOTAL À RÉGLER ICI",
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                    ),
                  ),
                  Text(
                    "${UIUtils.formatCents(resume.totalAReglerIciCents)}\$",
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 22,
                      color: offre.color,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 25),
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.green.shade50,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: Colors.green.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.calculate_outlined, color: Colors.green, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "VOTRE SOLDE CHEZ LE BAILLEUR",
                      style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _ligneCalcul(
                "Garantie totale (${resume.moisGarantie} mois)",
                "${UIUtils.formatCents(resume.garantieTotaleCents)}\$",
              ),
              if (avanceEffectiveActive && resume.avanceBailleurCents > 0)
                _ligneCalcul(
                  "Soustraction de votre avance",
                  "- ${UIUtils.formatCents(resume.avanceBailleurCents)}\$",
                  color: Colors.red,
                ),
              const Divider(),
              _ligneCalcul(
                "Reste à payer au propriétaire",
                "${UIUtils.formatCents(resume.resteAPayerBailleurCents)}\$",
                isBold: true,
                color: Colors.green.shade900,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _ligneCalcul(
    String label,
    String montant, {
    Color color = Colors.black,
    bool isBold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade800),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            montant,
            style: TextStyle(
              fontSize: 14,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomAction(
    BuildContext context,
    OffrePack offre,
    _ResumeFinancierOptionnel resume,
    bool avanceEffectiveActive,
    double tauxRemisePct,
  ) {
    return Container(
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: SafeArea(
        child: BoutonActionPrincipaleLouer(
          isLoading: false,
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => DetailsPaiementPage(
                  propriete: widget.propriete,
                  offre: offre,
                  partLocataire: FinancialHelper.fromCents(resume.partLocNetteCents),
                  avanceBailleurActive: avanceEffectiveActive,
                  tauxRemiseLocatairePct:
                      avanceEffectiveActive ? tauxRemisePct : 0.0,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // --- Widgets utilitaires ---

  Widget _buildHeaderExpertise(int score, int max, OffrePack offre) {
    return Column(
      children: [
        Text(
          "ANALYSE DE QUALITÉ TERMINÉE",
          style: TextStyle(
            color: Colors.grey.shade600,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 20),
        CircularPercentIndicator(
          radius: 80.0,
          lineWidth: 12.0,
          animation: true,
          percent: (score / max).clamp(0.0, 1.0),
          center: Text(
            "$score/$max",
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 26.0),
          ),
          footer: Padding(
            padding: const EdgeInsets.only(top: 15),
            child: Text(
              "PACK ${offre.titre.toUpperCase()}",
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: offre.color,
              ),
            ),
          ),
          circularStrokeCap: CircularStrokeCap.round,
          progressColor: offre.color,
          backgroundColor: Colors.grey.shade100,
        ),
      ],
    );
  }

  Widget _buildLiveActivity(String propertyId) {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('status_activite')
          .doc(propertyId)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || !snapshot.data!.exists) return const SizedBox.shrink();
        List<dynamic> ids = snapshot.data!.get('consultants_ids') ?? [];
        int count = ids.length;
        if (count <= 1) return const SizedBox.shrink();
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.orange.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.orange.shade100),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bolt, color: Colors.orange.shade800, size: 20),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  "$count locataires étudient cette propriété.",
                  style: TextStyle(
                    color: Colors.orange.shade900,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildGarantiesConfiance() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.blue.shade100),
      ),
      child: Column(
        children: [
          _infoRow(
            Icons.shield_outlined,
            "Réservez tranquille",
            "Si le bien ne correspond pas, nous vous accompagnons vers une alternative ou remboursons.",
          ),
          const Divider(),
          _infoRow(
            Icons.directions_car_filled,
            "Transport offert",
            "Profitez d'un transport gratuit vers la maison pour votre visite.",
          ),
        ],
      ),
    );
  }

  Widget _buildNoteAccompagnement(String companyName) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.green.shade200),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.handshake, color: Colors.green.shade700, size: 30),
          const SizedBox(width: 15),
          Expanded(
            child: Text(
              "Un expert $companyName vous accompagne jusqu'à la remise des clés.",
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSurpriseTeasing(OffrePack offre) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [offre.color.withOpacity(0.1), Colors.blue.shade50],
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.card_giftcard, color: offre.color, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              "Une surprise vous attend à l'étape suivante...",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: offre.color,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.blue.shade800, size: 24),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 12, color: Colors.black87, height: 1.3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageHeader() {
    if (widget.propriete.mainImage?.url != null &&
        widget.propriete.mainImage!.url!.startsWith('http')) {
      return CachedNetworkImage(
        imageUrl: widget.propriete.mainImage!.url!,
        fit: BoxFit.cover,
        placeholder: (context, url) => Container(
          color: Colors.grey.shade100,
          child: const Center(child: CircularProgressIndicator()),
        ),
        errorWidget: (context, url, error) => const Icon(Icons.broken_image),
      );
    }
    return Container(
      color: Colors.grey.shade200,
      child: const Icon(Icons.image_not_supported),
    );
  }

  Widget _buildPointsForts(FormulairePublicationModel f) {
    List<Widget> list = [];

    if (f.hasToiletteParentale == true) {
      list.add(_elementPoint("Chambre parentale avec toilette privative", Icons.wc));
    }
    if (f.hasToiletteInterneCommune == true) {
      list.add(_elementPoint("Toilette interne commune", Icons.bathtub_outlined));
    }
    if (f.hasToiletteExterne == true) {
      list.add(_elementPoint("Toilette externe (cour / parcelle)", Icons.clean_hands_outlined));
    }

    if (f.maisonEnEtage == true) list.add(_elementPoint("Appartement en étage", Icons.auto_awesome));
    if (f.maisonEnclos == true) list.add(_elementPoint("Propriété sécurisée (enclos)", Icons.security));
    if (f.bailleurHabiteAvec == false) {
      list.add(_elementPoint("Intimité totale (bailleur séparé)", Icons.no_accounts));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "ANALYSE DES POINTS FORTS",
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
        ),
        const Divider(),
        ...list,
      ],
    );
  }

  Widget _elementPoint(String text, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Colors.green),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _ResumeFinancierOptionnel {
  final int moisGarantie;
  final int partLocBruteCents;
  final int remiseCents;
  final int partLocNetteCents;
  final int avanceBailleurCents;
  final int partBailRestanteBailleurCents;
  final int totalAReglerIciCents;
  final int garantieTotaleCents;
  final int resteAPayerBailleurCents;

  const _ResumeFinancierOptionnel({
    required this.moisGarantie,
    required this.partLocBruteCents,
    required this.remiseCents,
    required this.partLocNetteCents,
    required this.avanceBailleurCents,
    required this.partBailRestanteBailleurCents,
    required this.totalAReglerIciCents,
    required this.garantieTotaleCents,
    required this.resteAPayerBailleurCents,
  });
}
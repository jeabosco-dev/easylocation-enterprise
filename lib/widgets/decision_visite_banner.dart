// lib/widgets/decision_visite_banner.dart

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:easylocation_mvp/constants/all_constants.dart';
import '../views/visites/decision_visite_page.dart';

class DecisionVisiteBanner extends StatefulWidget {
  final String uid;

  const DecisionVisiteBanner({
    super.key,
    required this.uid,
  });

  @override
  State<DecisionVisiteBanner> createState() => _DecisionVisiteBannerState();
}

class _DecisionVisiteBannerState extends State<DecisionVisiteBanner> {
  late Stream<QuerySnapshot> _facturesStream;

  @override
  void initState() {
    super.initState();
    _facturesStream = _buildStream(widget.uid);
  }

  @override
  void didUpdateWidget(covariant DecisionVisiteBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) {
      _facturesStream = _buildStream(widget.uid);
    }
  }

  Stream<QuerySnapshot> _buildStream(String uid) {
    return FirebaseFirestore.instance
        .collection(FirestoreCollections.factures)
        .where('clientId', isEqualTo: uid)
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.uid.isEmpty) return const SizedBox.shrink();

    return StreamBuilder<QuerySnapshot>(
      stream: _facturesStream,
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const SizedBox.shrink();
        }

        final docs = snapshot.data!.docs.where((doc) {
          final data = doc.data() as Map<String, dynamic>;
          final status = data[FactureFields.paymentStatus];
          final etape = data[FactureFields.etapeDossier];
          final hasConfirm =
              data.containsKey(FactureFields.confirmationLocataire);

          return status == FactureFields.statusPaid &&
              etape == FactureFields.etapeVisiteTerminee &&
              !hasConfirm;
        }).toList();

        if (docs.isEmpty) return const SizedBox.shrink();

        final factureDoc = docs.first;
        final data = factureDoc.data() as Map<String, dynamic>;
        final String propertyRef =
            data[FactureFields.refMaison] ?? data['houseId'] ?? "N/A";

        return Container(
          margin: const EdgeInsets.only(top: 18),
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.orange.shade50,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: Colors.orange.shade200),
          ),
          child: Row(
            children: [
              const Icon(Icons.fact_check_rounded,
                  color: Colors.orange, size: 30),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Visite effectuée ?",
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "Donnez votre verdict pour la propriété Réf: $propertyRef afin de débloquer vos clés.",
                      style: TextStyle(color: Colors.grey[700], fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => DecisionVisitePage(
                      factureId: factureDoc.id,
                      propertyRef: propertyRef,
                    ),
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text("Répondre"),
              ),
            ],
          ),
        );
      },
    );
  }
}
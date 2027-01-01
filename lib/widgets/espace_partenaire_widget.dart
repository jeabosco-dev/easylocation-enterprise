// lib/widgets/espace_partenaire_widget.dart

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'espace_parrain_c2c_widget.dart';
import 'partenaire/stat_comptes_card.dart';

class EspacePartenaireWidget extends StatelessWidget {
  const EspacePartenaireWidget({super.key});

  bool _isStaff(Map<String, dynamic>? u) {
    final roles = (u?['roles'] as List? ?? const [])
        .map((e) => e.toString().toLowerCase())
        .toSet();
    final mainRole = (u?['role'] ?? '').toString().toLowerCase();
    return roles.contains('agent') ||
        roles.contains('operations') ||
        mainRole == 'agent' ||
        mainRole == 'operations';
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const SizedBox.shrink();

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('utilisateurs')
          .doc(uid)
          .snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final Map<String, dynamic>? userData = snap.data?.data();
        final b2bId = (userData?['partner_linked_id'] ?? '').toString().trim();

        if (b2bId.isNotEmpty) {
          return _B2bOrStaffSheet(docId: b2bId, userData: userData);
        }
        if (_isStaff(userData)) {
          return _B2bOrStaffSheet(docId: uid, userData: userData, isStaff: true);
        }

        return FutureBuilder<int>(
          future: EspaceParrainC2cWidget.countFilleuls(uid),
          builder: (context, countSnap) {
            if (countSnap.connectionState == ConnectionState.waiting) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if ((countSnap.data ?? 0) > 0) {
              return EspaceParrainC2cWidget(uid: uid, userData: userData);
            }
            return _LockedSheet(onClose: () => Navigator.pop(context));
          },
        );
      },
    );
  }
}

class _B2bOrStaffSheet extends StatelessWidget {
  final String docId;
  final Map<String, dynamic>? userData;
  final bool isStaff;

  const _B2bOrStaffSheet({
    required this.docId,
    required this.userData,
    this.isStaff = false,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('partenaires')
          .doc(docId)
          .snapshots(),
      builder: (context, snap) {
        final Map<String, dynamic> d =
    snap.data?.data() ?? <String, dynamic>{};
        final solde = ((d['solde_commission'] ??
                    userData?['commission_credit'] ??
                    0.0) as num)
            .toDouble();
        final nom = (d['nom'] ??
                "${userData?['prenom'] ?? ''} ${userData?['nom'] ?? ''}")
            .toString()
            .trim();
        final comptes = ((d['stats_comptes'] ?? 0) as num).toInt();

        return Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 25),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                (nom.isEmpty ? 'Partenaire' : nom).toUpperCase(),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: Color(0xFF1E5D8F),
                ),
              ),
              Text(
                isStaff ? 'ÉQUIPE / AGENT' : 'PARTENAIRE B2B',
                style: const TextStyle(fontSize: 10, color: Colors.grey),
              ),
              const Divider(height: 24),
              Text(
                "${solde.toStringAsFixed(2)} \$",
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2E7D32),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: StatComptesCard(count: comptes)),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LockedSheet extends StatelessWidget {
  final VoidCallback onClose;
  const _LockedSheet({required this.onClose});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(25),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lock_outline_rounded,
              size: 50, color: Colors.orangeAccent),
          const SizedBox(height: 16),
          const Text("Espace réservé aux partenaires",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          const Text(
            "Accessible aux partenaires B2B, agents, ou parrains ayant au moins un filleul.",
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: onClose,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E5D8F),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: const Text("OK, COMPRIS"),
            ),
          ),
        ],
      ),
    );
  }
}
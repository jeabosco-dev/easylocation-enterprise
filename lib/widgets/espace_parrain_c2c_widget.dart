// lib/widgets/espace_parrain_c2c_widget.dart

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'partenaire/stat_comptes_card.dart';

class EspaceParrainC2cWidget extends StatelessWidget {
  final String uid;
  final Map<String, dynamic>? userData;

  const EspaceParrainC2cWidget({
    super.key,
    required this.uid,
    required this.userData,
  });

  static Future<int> countFilleuls(String uid) async {
    final docs = await _loadMergedFilleuls(uid);
    return docs.length;
  }

  static Future<List<_FilleulEntry>> _loadMergedFilleuls(String uid) async {
    final db = FirebaseFirestore.instance;
    final Map<String, _FilleulEntry> byId = {};

    try {
      final byReferrer = await db
          .collection('utilisateurs')
          .where('referrerId', isEqualTo: uid)
          .limit(20)
          .get();

      for (final doc in byReferrer.docs) {
        final d = doc.data();
        final prenom = (d['prenom'] ?? 'Utilisateur').toString();
        final nom = (d['nom'] ?? '').toString();
        final maskedPrenom = prenom.length > 3
            ? "${prenom.substring(0, 3)}${'*' * (prenom.length - 3)}"
            : prenom;
        final maskedName =
            "$maskedPrenom ${nom.isNotEmpty ? '${nom[0]}.' : ''}".trim();
        final roles = d['roles'] is List ? (d['roles'] as List) : const [];
        final statut = roles.isNotEmpty
            ? roles.join(' · ')
            : (d['role'] ?? 'Inscrit').toString();
        final ts = d['createdAt'] as Timestamp?;

        byId[doc.id] = _FilleulEntry(
          name: maskedName,
          statut: statut,
          date: ts?.toDate(),
        );
      }
    } catch (_) {}

    try {
      final sub = await db
          .collection('partenaires')
          .doc(uid)
          .collection('filleuls')
          .orderBy('date', descending: true)
          .limit(20)
          .get();

      for (final doc in sub.docs) {
        final d = doc.data();
        final ts = d['date'] as Timestamp?;
        byId.putIfAbsent(
          doc.id,
          () => _FilleulEntry(
            name: (d['masked_name'] ?? 'Utilisateur').toString(),
            statut: (d['statut'] ?? 'Inscrit').toString(),
            date: ts?.toDate(),
          ),
        );
      }
    } catch (_) {}

    final list = byId.values.toList();
    list.sort((a, b) =>
        (b.date ?? DateTime(2000)).compareTo(a.date ?? DateTime(2000)));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final fullName =
        "${userData?['prenom'] ?? ''} ${userData?['nom'] ?? ''}".trim();
    final nomAffichage = fullName.isEmpty ? "Parrain C2C" : fullName;

    return FutureBuilder<List<_FilleulEntry>>(
      future: _loadMergedFilleuls(uid),
      builder: (context, snap) {
        final filleuls = snap.data ?? const <_FilleulEntry>[];
        final int comptes = filleuls.length;

        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 25),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 18),
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                Row(
                  children: [
                    const Icon(Icons.people_alt_rounded,
                        color: Color(0xFF1E5D8F), size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nomAffichage.toUpperCase(),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: Color(0xFF1E5D8F),
                            ),
                          ),
                          const Text(
                            "EASYLOCATION - PARRAIN C2C",
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.grey,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 28),
                Text(
                  "$comptes filleul(s) inscrit(s) via votre lien",
                  style: const TextStyle(
                    fontSize: 18,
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
                const SizedBox(height: 20),
                const Text(
                  "MES FILLEULS (C2C)",
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 8),
                if (snap.connectionState == ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (filleuls.isEmpty)
                  const Text(
                    "Aucun filleul enregistré pour le moment.",
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filleuls.take(5).length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final f = filleuls[i];
                      final d = f.date;
                      final dateStr = d != null
                          ? "${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}"
                          : "--/--/----";
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(f.name,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 13)),
                        subtitle: Text("Date : $dateStr",
                            style: const TextStyle(
                                fontSize: 11, color: Colors.grey)),
                        trailing: Text(f.statut,
                            style: const TextStyle(
                                fontSize: 10, fontWeight: FontWeight.bold)),
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FilleulEntry {
  final String name;
  final String statut;
  final DateTime? date;

  const _FilleulEntry({
    required this.name,
    required this.statut,
    required this.date,
  });
}
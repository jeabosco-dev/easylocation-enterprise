import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';

class OngletDemandesSuppressionComptes extends StatefulWidget {
  const OngletDemandesSuppressionComptes({super.key});

  @override
  State<OngletDemandesSuppressionComptes> createState() =>
      _OngletDemandesSuppressionComptesState();
}

class _OngletDemandesSuppressionComptesState
    extends State<OngletDemandesSuppressionComptes> {
  String _statusFilter = 'pending'; // pending | approved | rejected | all
  final Set<String> _processingIds = {};
  String? _lastLoggedError;

  void _logFirestoreError(Object error) {
    final raw = error.toString();
    if (_lastLoggedError == raw) return;
    _lastLoggedError = raw;

    final match = RegExp(r'https://console\.firebase\.google\.com/\S+')
        .firstMatch(raw);
    debugPrint('🔥 [ComptesSuppression] Erreur Firestore : $raw');
    if (match != null) {
      final cleanUrl = match.group(0)!.replaceAll(RegExp(r'[)\],.]+$'), '');
      debugPrint('🔗 [ComptesSuppression] Lien index : $cleanUrl');
    }
  }

  Future<void> _callUser(BuildContext context, String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (cleaned.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aucun numéro de téléphone disponible.')),
      );
      return;
    }

    final uri = Uri.parse('tel:$cleaned');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      await Clipboard.setData(ClipboardData(text: cleaned));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Appel non supporté ici : numéro $cleaned copié.')),
        );
      }
    }
  }

 Future<void> _reviewRequest({
  required DocumentSnapshot<Map<String, dynamic>> doc,
  required String newStatus,
}) async {
    final noteController = TextEditingController();
    final bool isApprove = newStatus == 'approved';

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isApprove ? 'Valider la suppression' : 'Refuser la demande'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isApprove
                  ? 'Confirmez-vous avoir vérifié l’identité du client par appel ? La demande passera en statut « approuvée ».'
                  : 'La demande sera marquée comme refusée et le compte restera actif.',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Note interne (appel, vérification, motif...)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: isApprove ? Colors.red : Colors.blueGrey,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(isApprove ? 'Valider' : 'Refuser'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      noteController.dispose();
      return;
    }

    final reviewerId = FirebaseAuth.instance.currentUser?.uid ?? 'admin';
    setState(() => _processingIds.add(doc.id));

    try {
      await doc.reference.update({
        'status': newStatus,
        'reviewedAt': FieldValue.serverTimestamp(),
        'reviewedBy': reviewerId,
        'adminNote':
            noteController.text.trim().isEmpty ? null : noteController.text.trim(),
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isApprove
                  ? 'Demande approuvée. Exécutez le nettoyage Auth/données côté backend.'
                  : 'Demande refusée.',
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('🔥 [ComptesSuppression] Erreur update : $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur lors de la mise à jour : $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _processingIds.remove(doc.id));
      noteController.dispose();
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'approved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'approved':
        return 'Approuvée';
      case 'rejected':
        return 'Refusée';
      default:
        return 'En attente';
    }
  }

  @override
  Widget build(BuildContext context) {
Query<Map<String, dynamic>> query =
    FirebaseFirestore.instance
        .collection('account_deletion_requests')
        .orderBy('createdAt', descending: true);

    if (_statusFilter != 'all') {
      query = query.where('status', isEqualTo: _statusFilter);
    }

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Filtre :', style: TextStyle(fontWeight: FontWeight.bold)),
              for (final entry in const [
                ('pending', 'En attente'),
                ('approved', 'Approuvées'),
                ('rejected', 'Refusées'),
                ('all', 'Toutes'),
              ])
                ChoiceChip(
                  label: Text(entry.$2),
                  selected: _statusFilter == entry.$1,
                  onSelected: (_) => setState(() {
                    _statusFilter = entry.$1;
                    _lastLoggedError = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: query.snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  _logFirestoreError(snapshot.error!);
                  return Center(
                    child: Text('Erreur de chargement : ${snapshot.error}'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final docs = snapshot.data!.docs;
                if (docs.isEmpty) {
                  return const Center(
                    child: Text('Aucune demande de suppression de compte.'),
                  );
                }

                return ListView.separated(
                  itemCount: docs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final data = doc.data();
                    final fullName =
                        (data['fullName'] ?? 'Non renseigné').toString();
                    final phone = (data['telephone'] ?? '').toString();
                    final email = (data['email'] ?? '').toString();
                    final roles = (data['roles'] ?? '').toString();
                    final reason = (data['reason'] ?? '').toString();
                    final status = (data['status'] ?? 'pending').toString();
                    final adminNote = (data['adminNote'] ?? '').toString();
                    final isBusy = _processingIds.contains(doc.id);

                    return Card(
                      elevation: 2,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    fullName,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                Chip(
                                  label: Text(
                                    _statusLabel(status),
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                  backgroundColor: _statusColor(status),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Tél : ${phone.isEmpty ? "—" : phone} • Rôles : ${roles.isEmpty ? "—" : roles}',
                            ),
                            if (email.isNotEmpty) Text('Email : $email'),
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text('Motif : $reason'),
                            ),
                            if (adminNote.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Note admin : $adminNote',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontStyle: FontStyle.italic,
                                  color: Colors.blueGrey.shade700,
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => _callUser(context, phone),
                                  icon: const Icon(Icons.phone),
                                  label: const Text('Appeler'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: phone.isEmpty
                                      ? null
                                      : () async {
                                          await Clipboard.setData(
                                            ClipboardData(text: phone),
                                          );
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              const SnackBar(
                                                content: Text('Numéro copié.'),
                                              ),
                                            );
                                          }
                                        },
                                  icon: const Icon(Icons.copy),
                                  label: const Text('Copier N°'),
                                ),
                                if (status == 'pending') ...[
                                  ElevatedButton.icon(
                                    onPressed: isBusy
                                        ? null
                                        : () => _reviewRequest(
                                              doc: doc,
                                              newStatus: 'approved',
                                            ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.red,
                                      foregroundColor: Colors.white,
                                    ),
                                    icon: const Icon(Icons.delete_forever),
                                    label: const Text('Valider la suppression'),
                                  ),
                                  ElevatedButton.icon(
                                    onPressed: isBusy
                                        ? null
                                        : () => _reviewRequest(
                                              doc: doc,
                                              newStatus: 'rejected',
                                            ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.blueGrey,
                                      foregroundColor: Colors.white,
                                    ),
                                    icon: const Icon(Icons.close),
                                    label: const Text('Refuser'),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'package:easylocation_mvp/models/property_model.dart';
import 'package:easylocation_mvp/constants/all_constants.dart';
import 'package:easylocation_mvp/providers/user_profile_provider.dart';
import 'package:easylocation_mvp/services/service_journal.dart';

class RequestPropertyDeletionDialog extends StatefulWidget {
  final Property property;
  const RequestPropertyDeletionDialog({super.key, required this.property});

  @override
  State<RequestPropertyDeletionDialog> createState() =>
      _RequestPropertyDeletionDialogState();
}

class _RequestPropertyDeletionDialogState
    extends State<RequestPropertyDeletionDialog> {
  final _reasonController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submitRequest() async {
    if (!_formKey.currentState!.validate()) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Session expirée. Veuillez vous reconnecter.')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final userData =
          Provider.of<UserProfileProvider>(context, listen: false).userData;
      final String fullName = [
        userData?.prenom ?? '',
        userData?.nom ?? '',
      ].where((s) => s.trim().isNotEmpty).join(' ').trim();
      final String telephone =
          (userData?.telephone ?? user.phoneNumber ?? '').trim();

      // Anti-doublon : une seule demande en attente par propriété (filtrée par bailleurId pour les règles Firestore)
      final existing = await FirebaseFirestore.instance
          .collection('property_deletion_requests')
          .where('bailleurId', isEqualTo: user.uid)
          .where('propertyId', isEqualTo: widget.property.id)
          .where('status', isEqualTo: 'pending')
          .limit(1)
          .get();

      if (existing.docs.isNotEmpty) {
        if (mounted) {
          Navigator.of(context).pop();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Une demande de suppression est déjà en cours de validation pour cette propriété.',
              ),
              duration: Duration(seconds: 5),
            ),
          );
        }
        return;
      }

      await FirebaseFirestore.instance
          .collection('property_deletion_requests')
          .add({
        'propertyId': widget.property.id,
        'propertyRef': widget.property.referenceCourte,
        'propertyTitle': widget.property.title,
        'bailleurId': user.uid,
        'bailleurName': fullName.isNotEmpty ? fullName : 'Non renseigné',
        'telephone': telephone,
        'reason': _reasonController.text.trim(),
        'status': 'pending', // pending | approved | rejected
        'createdAt': FieldValue.serverTimestamp(),
        'reviewedAt': null,
        'reviewedBy': null,
        'adminNote': null,
      });

      // Optionnel : archiver immédiatement le bien pour le retirer du marché pendant l'examen
      await FirebaseFirestore.instance
          .collection(FirestoreCollections.properties)
          .doc(widget.property.id)
          .update({
        FirestoreFields.status: 'archive',
        'updatedAt': FieldValue.serverTimestamp(),
      });

      await ServiceJournal.enregistrerActivite(
        activite: 'Demande de suppression envoyée : ${widget.property.title}',
        type: 'demande_suppression_bien',
      );

      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Demande transmise au backoffice. Le bien a été mis en archive en attendant vérification.',
            ),
            duration: Duration(seconds: 5),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Impossible d’envoyer la demande : $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Demander la suppression du bien'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Bien : ${widget.property.title} (${widget.property.referenceCourte})',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 10),
              const Text(
                'Pour protéger vos annonces, contrats et historiques, la suppression définitive est validée par notre équipe après vérification.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _reasonController,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Motif de la demande (ex. vente hors plateforme, erreur)...',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().length < 5) {
                    return 'Veuillez préciser le motif (au moins 5 caractères).';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
          ),
          onPressed: _isLoading ? null : _submitRequest,
          child: _isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : const Text('Envoyer la demande'),
        ),
      ],
    );
  }
}
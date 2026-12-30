import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import '../providers/user_profile_provider.dart';

class DeleteAccountDialog extends StatefulWidget {
  final String userRole;
  const DeleteAccountDialog({super.key, required this.userRole});

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _reasonController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submitDeletionRequest() async {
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
      final userData = Provider.of<UserProfileProvider>(context, listen: false).userData;
      final String nomComplet = [
        userData?.prenom ?? '',
        userData?.nom ?? '',
      ].where((s) => s.trim().isNotEmpty).join(' ').trim();

      final String telephone = (userData?.telephone ?? user.phoneNumber ?? '').trim();
      final String email = (userData?.email ?? user.email ?? '').trim();

      // Évite les doublons si une demande est déjà en attente pour ce compte
      final existing = await FirebaseFirestore.instance
          .collection('account_deletion_requests')
          .where('userId', isEqualTo: user.uid)
          .where('status', isEqualTo: 'pending')
          .limit(1)
          .get();

      if (existing.docs.isNotEmpty) {
        if (mounted) {
          Navigator.of(context).pop();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Une demande de suppression est déjà en cours d’examen pour votre compte.',
              ),
              duration: Duration(seconds: 5),
            ),
          );
        }
        return;
      }

      await FirebaseFirestore.instance.collection('account_deletion_requests').add({
        'userId': user.uid,
        'fullName': nomComplet.isNotEmpty ? nomComplet : 'Non renseigné',
        'telephone': telephone,
        'email': email,
        'roles': widget.userRole,
        'reason': _reasonController.text.trim(),
        'status': 'pending', // pending | approved | rejected
        'createdAt': FieldValue.serverTimestamp(),
        'reviewedAt': null,
        'reviewedBy': null,
        'adminNote': null,
      });

      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Demande enregistrée. Notre équipe vous contactera pour vérifier votre identité avant toute action.',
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
      title: const Text("Demander la suppression du compte"),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Pour protéger votre compte, la suppression n’est pas immédiate. Indiquez le motif de votre demande : notre équipe vous contactera afin de confirmer votre identité avant validation.",
                style: TextStyle(fontSize: 14),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _reasonController,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: "Expliquez brièvement pourquoi vous souhaitez supprimer votre compte...",
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Veuillez indiquer votre motif.';
                  }
                  if (value.trim().length < 5) {
                    return 'Veuillez préciser un peu plus votre motif.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              Text(
                "Vos coordonnées liées au compte seront transmises au support pour vérification.",
                style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
          child: const Text("Annuler"),
        ),
        ElevatedButton(
          onPressed: _isLoading ? null : _submitDeletionRequest,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
          ),
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : const Text("Envoyer la demande"),
        ),
      ],
    );
  }
}
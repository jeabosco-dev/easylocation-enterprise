import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/user_profile_provider.dart';

class AjouterRoleTile extends StatelessWidget {
  const AjouterRoleTile({super.key});

  static const List<String> _allRoles = ['locataire', 'bailleur'];

  @override
  Widget build(BuildContext context) {
    return Consumer<UserProfileProvider>(
      builder: (context, provider, _) {
        final user = provider.userData;
        if (user == null) return const SizedBox.shrink();

        final missingRoles =
            _allRoles.where((r) => !user.roles.contains(r)).toList();
        if (missingRoles.isEmpty) return const SizedBox.shrink();

        final String targetRole = missingRoles.first;
        final String label = targetRole == 'bailleur'
            ? 'Devenir Bailleur'
            : 'Devenir Locataire';

        return ListTile(
          leading: Icon(
            Icons.person_add_alt_1_outlined,
            color: Theme.of(context).colorScheme.primary,
          ),
          title: Text(label),
          subtitle: const Text('Ajouter un second rôle à ce compte'),
          onTap: () {
            Navigator.pop(context); // Ferme le drawer
            _openAddRoleDialog(context, uid: user.uid, role: targetRole);
          },
        );
      },
    );
  }

  void _openAddRoleDialog(
    BuildContext context, {
    required String uid,
    required String role,
  }) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => _ConfirmAddRoleDialog(uid: uid, role: role),
    );
  }
}

class _ConfirmAddRoleDialog extends StatefulWidget {
  final String uid;
  final String role;

  const _ConfirmAddRoleDialog({required this.uid, required this.role});

  @override
  State<_ConfirmAddRoleDialog> createState() => _ConfirmAddRoleDialogState();
}

class _ConfirmAddRoleDialogState extends State<_ConfirmAddRoleDialog> {
  bool _saving = false;

  Future<void> _confirm() async {
    setState(() => _saving = true);
    try {
      final authUid = FirebaseAuth.instance.currentUser?.uid ?? widget.uid;
      final docRef = FirebaseFirestore.instance.collection('utilisateurs').doc(authUid);

      await docRef.set({
        'roles': FieldValue.arrayUnion([widget.role]),
        'activeRole': widget.role,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;
      await context.read<UserProfileProvider>().loadUser(authUid);

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Rôle ${widget.role} ajouté avec succès.')),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Impossible d'ajouter le rôle.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final roleLabel = widget.role == 'bailleur' ? 'Bailleur' : 'Locataire';
    return AlertDialog(
      title: Text('Ajouter le rôle $roleLabel'),
      content: Text(
        'Votre identité actuelle restera conservée. Voulez-vous activer le profil $roleLabel sur ce compte ?',
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _confirm,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Confirmer'),
        ),
      ],
    );
  }
}
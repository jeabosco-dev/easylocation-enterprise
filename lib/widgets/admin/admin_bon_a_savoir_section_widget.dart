import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../constants/all_constants.dart';
import '../../models/property_model.dart';

class AdminBonASavoirSectionWidget extends StatefulWidget {
  final Property property;
  final Future<void> Function() onUpdated;

  const AdminBonASavoirSectionWidget({
    super.key,
    required this.property,
    required this.onUpdated,
  });

  @override
  State<AdminBonASavoirSectionWidget> createState() =>
      _AdminBonASavoirSectionWidgetState();
}

class _AdminBonASavoirSectionWidgetState
    extends State<AdminBonASavoirSectionWidget> {
  static const List<String> _presets = [
    'Famille peu nombreuse souhaitée',
    'Le propriétaire ne souhaite pas de rentrées tardives',
    'Le propriétaire souhaite un ménage calme et respectueux',
  ];

  late Set<String> _selected;
  late TextEditingController _noteController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selected = _extractInitialTags(widget.property);
    _noteController =
        TextEditingController(text: _extractInitialNote(widget.property));
  }

  Set<String> _extractInitialTags(Property p) {
    // Adapte selon ton PropertyModel si tu ajoutes un getter dédié
    return <String>{};
  }

  String _extractInitialNote(Property p) {
    return '';
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      await FirebaseFirestore.instance
          .collection(FirestoreCollections.properties)
          .doc(widget.property.id)
          .set({
        'bonASavoir': _selected.toList(),
        'bonASavoirNote': _noteController.text.trim(),
        'bonASavoirUpdatedAt': FieldValue.serverTimestamp(),
        if (uid != null) 'bonASavoirUpdatedBy': uid,
      }, SetOptions(merge: true));

      await widget.onUpdated();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Section « Bon à savoir » enregistrée.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur : $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.info_outline, size: 18, color: Color(0xFF2475A9)),
                SizedBox(width: 8),
                Text(
                  'BON À SAVOIR',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: _presets.map((label) {
                final active = _selected.contains(label);
                return FilterChip(
                  label: Text(label, style: const TextStyle(fontSize: 12)),
                  selected: active,
                  onSelected: (v) {
                    setState(() {
                      if (v) {
                        _selected.add(label);
                      } else {
                        _selected.remove(label);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Autre (à préciser)',
                hintText: 'Autres consignes ou exigences du bailleur non listées ci-dessus...',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save, size: 18),
                label: const Text('Enregistrer'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
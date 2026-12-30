import 'package:flutter/material.dart';
import 'package:easylocation_mvp/models/property_model.dart';
import 'package:easylocation_mvp/widgets/request_property_deletion_dialog.dart';

class BoutonDemandeSuppressionWidget extends StatelessWidget {
  final Property property;
  final VoidCallback? onActionComplete;

  const BoutonDemandeSuppressionWidget({
    super.key,
    required this.property,
    this.onActionComplete,
  });

  Future<void> _openDeletionRequest(BuildContext context) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RequestPropertyDeletionDialog(property: property),
    );
    onActionComplete?.call();
  }

  @override
  Widget build(BuildContext context) {
    const Color themeColor = Colors.red;

    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: themeColor.withOpacity(0.08),
        foregroundColor: themeColor,
        elevation: 0,
        side: BorderSide(color: themeColor.withOpacity(0.25)),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      onPressed: () => _openDeletionRequest(context),
      icon: const Icon(Icons.delete_outline, size: 16),
      label: const Text(
        'Demander suppression',
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
      ),
    );
  }
}
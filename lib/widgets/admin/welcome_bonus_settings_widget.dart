import 'package:flutter/material.dart';

class WelcomeBonusSettingsWidget extends StatelessWidget {
  final bool isActive;
  final TextEditingController amountController;
  final TextEditingController durationController;
  final ValueChanged<bool> onToggle;

  const WelcomeBonusSettingsWidget({
    super.key,
    required this.isActive,
    required this.amountController,
    required this.durationController,
    required this.onToggle,
  });

  static Map<String, dynamic> fromFirestore(Map<String, dynamic>? data) {
    final bonus = data ?? const <String, dynamic>{};
    return {
      'is_active': bonus['is_active'] ?? false,
      'amount': bonus['amount']?.toString() ?? '5',
      'duration_days': bonus['duration_days']?.toString() ?? '30',
    };
  }

  Map<String, dynamic> toFirestore() {
    return {
      'is_active': isActive,
      'amount': double.tryParse(amountController.text.trim()) ?? 5.0,
      'duration_days': int.tryParse(durationController.text.trim()) ?? 30,
    };
  }

  Widget _buildField(
    TextEditingController controller,
    String label,
    IconData icon,
    double width, {
    bool isNumeric = false,
  }) {
    return SizedBox(
      width: width,
      child: TextFormField(
        controller: controller,
        keyboardType: isNumeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "🎁 Bonus de Bienvenue",
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const Text(
          "Ces crédits sont offerts automatiquement à chaque nouvel utilisateur inscrit.",
          style: TextStyle(color: Colors.grey),
        ),
        const SizedBox(height: 20),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: Colors.grey.shade300),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text("Activer le bonus de bienvenue"),
                  subtitle: Text(
                    isActive
                        ? "Le bonus est actuellement DISTRIBUÉ"
                        : "Le bonus est actuellement DÉSACTIVÉ",
                  ),
                  value: isActive,
                  onChanged: onToggle,
                ),
                const Divider(),
                Wrap(
                  spacing: 20,
                  runSpacing: 20,
                  children: [
                    _buildField(
                      amountController,
                      "Montant Offert (\$)",
                      Icons.monetization_on,
                      300,
                      isNumeric: true,
                    ),
                    _buildField(
                      durationController,
                      "Durée de validité (Jours)",
                      Icons.timer,
                      300,
                      isNumeric: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
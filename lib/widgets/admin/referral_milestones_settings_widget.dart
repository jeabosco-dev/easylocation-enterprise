import 'package:flutter/material.dart';

class ReferralMilestonesSettingsWidget extends StatelessWidget {
  final bool isActive;
  final TextEditingController milestoneSizeController;
  final TextEditingController rewardUsdController;
  final ValueChanged<bool> onToggle;

  const ReferralMilestonesSettingsWidget({
    super.key,
    required this.isActive,
    required this.milestoneSizeController,
    required this.rewardUsdController,
    required this.onToggle,
  });

  static Map<String, dynamic> fromFirestore(Map<String, dynamic>? data) {
    final config = data ?? const <String, dynamic>{};
    final rawSize = (config['milestone_size'] as num?)?.toInt() ?? 10;
    return {
      'is_active': config['is_active'] as bool? ?? true,
      'milestone_size': (rawSize > 0 ? rawSize : 10).toString(),
      'reward_usd': (config['reward_usd'] as num?)?.toString() ?? '1.0',
    };
  }

  Map<String, dynamic> toFirestore() {
    final parsedSize = int.tryParse(milestoneSizeController.text.trim()) ?? 10;
    final parsedReward =
        double.tryParse(rewardUsdController.text.trim().replaceAll(',', '.')) ??
            1.0;

    return {
      'is_active': isActive,
      'milestone_size': parsedSize > 0 ? parsedSize : 10,
      'reward_usd': parsedReward >= 0 ? parsedReward : 1.0,
    };
  }

  Widget _buildField(
    TextEditingController controller,
    String label,
    IconData icon,
    double width, {
    bool isNumeric = false,
    String? Function(String?)? validator,
  }) {
    return SizedBox(
      width: width,
      child: TextFormField(
        controller: controller,
        keyboardType: isNumeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        validator: validator,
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
          "🏆 Paliers de Parrainage (C2C & B2B)",
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const Text(
          "Définit la tranche de filleuls inscrits et la commission versée à chaque palier atteint.",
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
                  title: const Text("Activer les primes par palier"),
                  subtitle: Text(
                    isActive
                        ? "Les commissions de palier sont actuellement ACTIVES"
                        : "Les commissions de palier sont actuellement DÉSACTIVÉES",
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
                      milestoneSizeController,
                      "Taille du palier (filleuls)",
                      Icons.groups_rounded,
                      300,
                      isNumeric: true,
                      validator: (value) {
                        final n = int.tryParse((value ?? '').trim());
                        if (n == null || n <= 0) {
                          return "Entrez un entier supérieur à 0";
                        }
                        return null;
                      },
                    ),
                    _buildField(
                      rewardUsdController,
                      "Commission par palier (\$)",
                      Icons.payments_rounded,
                      300,
                      isNumeric: true,
                      validator: (value) {
                        final d = double.tryParse(
                            (value ?? '').trim().replaceAll(',', '.'));
                        if (d == null || d < 0) {
                          return "Entrez un montant valide";
                        }
                        return null;
                      },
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
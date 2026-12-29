import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class AdvanceBailleurSettingsWidget extends StatefulWidget {
  const AdvanceBailleurSettingsWidget({super.key});

  @override
  State<AdvanceBailleurSettingsWidget> createState() =>
      _AdvanceBailleurSettingsWidgetState();
}

class _AdvanceBailleurSettingsWidgetState
    extends State<AdvanceBailleurSettingsWidget> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final TextEditingController _discountController =
      TextEditingController(text: "5.0");

  bool _enabled = true; // Kill switch global (disponibilité de l'option)
  bool _defaultEnabled = false; // Pré-coché par défaut si _enabled == true
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  Future<void> _loadConfig() async {
    try {
      final doc =
          await _firestore.collection('settings').doc('app_config').get();
      if (doc.exists && mounted) {
        final data = doc.data() as Map<String, dynamic>;
        final rawConfig = data['advance_bailleur_config'];

        if (rawConfig is Map) {
          final config = Map<String, dynamic>.from(rawConfig);
          final num rate = (config['discount_percent'] as num?) ??
              (data['advance_bailleur_discount_percent'] as num?) ??
              5.0;
          _discountController.text = rate.clamp(0.0, 30.0).toString();
          _enabled = config['enabled'] as bool? ?? true;
          _defaultEnabled =
              _enabled ? (config['default_enabled'] as bool? ?? false) : false;
        } else {
          // Repli ponctuel si seul l'ancien champ racine existe encore
          final num legacyRate =
              (data['advance_bailleur_discount_percent'] as num?) ?? 5.0;
          _discountController.text = legacyRate.clamp(0.0, 30.0).toString();
          _enabled = true;
          _defaultEnabled = false;
        }
      }
    } catch (e) {
      debugPrint("Erreur chargement avance bailleur: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveConfig() async {
    final parsed = double.tryParse(
      _discountController.text.trim().replaceAll(',', '.'),
    );

    if (parsed == null || parsed < 0 || parsed > 30) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Entrez un taux valide entre 0 % et 30 %."),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    final double cleanRate = parsed.clamp(0.0, 30.0);
    final bool effectiveDefault = _enabled ? _defaultEnabled : false;

    setState(() => _isSaving = true);

    try {
      // Source de vérité unique : advance_bailleur_config
      await _firestore.collection('settings').doc('app_config').set({
        'advance_bailleur_config': {
          'enabled': _enabled,
          'default_enabled': effectiveDefault,
          'discount_percent': cleanRate,
        },
        'last_updated': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      _discountController.text = cleanRate.toString();
      _defaultEnabled = effectiveDefault;

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _enabled
                  ? "✅ Avance bailleur active (${cleanRate.toStringAsFixed(1)} %)."
                  : "⏸️ Avance bailleur suspendue pour les nouveaux dossiers.",
            ),
            backgroundColor: _enabled ? Colors.green : Colors.blueGrey,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("❌ Erreur sauvegarde : $e")),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  void dispose() {
    _discountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Avance commission bailleur (remise locataire)",
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              "Source unique Firestore : settings/app_config → advance_bailleur_config",
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text("Activer l'option d'avance bailleur"),
              subtitle: Text(
                _enabled
                    ? "Disponible pour les locataires sur l'expertise et le paiement."
                    : "Suspendue : masquée côté client, aucune remise d'avance appliquée.",
              ),
              value: _enabled,
              onChanged: (val) {
                setState(() {
                  _enabled = val;
                  if (!val) _defaultEnabled = false;
                });
              },
            ),
            const Divider(),
            const SizedBox(height: 8),
            SizedBox(
              width: 340,
              child: TextFormField(
                controller: _discountController,
                enabled: _enabled,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: "Taux de remise locataire (%)",
                  helperText: "Borné entre 0 % et 30 %",
                  prefixIcon: Icon(Icons.percent),
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text("Pré-cocher par défaut"),
              subtitle: const Text(
                "Si activé, l'interrupteur est pré-coché sur le rapport d'expertise.",
              ),
              value: _enabled && _defaultEnabled,
              onChanged: _enabled
                  ? (val) => setState(() => _defaultEnabled = val)
                  : null,
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _isSaving ? null : _saveConfig,
              icon: _isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save),
              label: Text(
                _isSaving ? "Enregistrement..." : "Enregistrer cette option",
              ),
            ),
          ],
        ),
      ),
    );
  }
}
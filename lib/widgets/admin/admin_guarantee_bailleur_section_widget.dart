// lib/widgets/admin/admin_guarantee_bailleur_section_widget.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AdminGuaranteeBailleurSectionWidget extends StatefulWidget {
  final Map<String, dynamic>? initialConfig;
  final int? initialDaysFallback;
  final VoidCallback? onSaved;

  const AdminGuaranteeBailleurSectionWidget({
    super.key,
    this.initialConfig,
    this.initialDaysFallback,
    this.onSaved,
  });

  @override
  State<AdminGuaranteeBailleurSectionWidget> createState() =>
      _AdminGuaranteeBailleurSectionWidgetState();
}

class _AdminGuaranteeBailleurSectionWidgetState
    extends State<AdminGuaranteeBailleurSectionWidget> {
  static const Color _primaryBlue = Color(0xFF2475A9);
  static const int _minDays = 1;
  static const int _maxDays = 365;
  static const int _defaultDays = 60;

  late bool _enabled;
  late final TextEditingController _daysController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final cfg = widget.initialConfig;
    _enabled = cfg?['enabled'] as bool? ?? true;

    final rawDays = (cfg?['days'] as num?)?.toInt() ??
        (cfg?['delay_days'] as num?)?.toInt() ??
        widget.initialDaysFallback ??
        _defaultDays;
    final clampedDays = rawDays.clamp(_minDays, _maxDays);
    _daysController = TextEditingController(text: clampedDays.toString());
  }

  @override
  void dispose() {
    _daysController.dispose();
    super.dispose();
  }

  int _parseClampedDays() {
    final parsed = int.tryParse(_daysController.text.trim());
    if (parsed == null) return _defaultDays;
    return parsed.clamp(_minDays, _maxDays);
  }

  Future<void> _saveConfig() async {
    final days = _parseClampedDays();
    _daysController.text = days.toString();

    setState(() => _isSaving = true);
    try {
      await FirebaseFirestore.instance
          .collection('settings')
          .doc('app_config')
          .set({
        'guarantee_bailleur_config': {
          'enabled': _enabled,
          'days': days,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        'guarantee_bailleur_days': days,
      }, SetOptions(merge: true));

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _enabled
                ? 'Garantie bailleur enregistrée : $days jours.'
                : 'Garantie bailleur désactivée ($days jours conservés).',
          ),
          backgroundColor: Colors.green.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
      widget.onSaved?.call();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erreur de sauvegarde : $e'),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final previewDays = _parseClampedDays();

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.timer_outlined, color: _primaryBlue, size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Garantie délai bailleur (commission offerte)',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: _primaryBlue,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Si un bien n\'est pas loué dans le délai configuré (à partir de createdAt), la commission bailleur passe à 0 \$ lors de la facturation.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeColor: _primaryBlue,
              value: _enabled,
              title: const Text(
                'Activer la garantie délai bailleur',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                _enabled
                    ? 'Active : exonération automatique au-delà de $previewDays jours.'
                    : 'Suspendue : la commission bailleur reste appliquée quel que soit l\'âge.',
                style: const TextStyle(fontSize: 12),
              ),
              onChanged: _isSaving
                  ? null
                  : (val) => setState(() => _enabled = val),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                SizedBox(
                  width: 170,
                  child: TextFormField(
                    controller: _daysController,
                    enabled: !_isSaving,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Délai (jours)',
                      helperText: 'Borné de 1 à 365',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [30, 45, 60, 90].map((preset) {
                      final isSelected = previewDays == preset;
                      return ChoiceChip(
                        label: Text('${preset}j'),
                        selected: isSelected,
                        onSelected: _isSaving
                            ? null
                            : (_) => setState(
                                  () => _daysController.text = preset.toString(),
                                ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                onPressed: _isSaving ? null : _saveConfig,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primaryBlue,
                  foregroundColor: Colors.white,
                ),
                icon: _isSaving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_outlined, size: 18),
                label: Text(_isSaving ? 'Enregistrement...' : 'Enregistrer'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
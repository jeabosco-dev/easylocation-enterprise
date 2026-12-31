// lib/widgets/garantie_bailleur_banner_widget.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/config_service.dart';
import '../utils/garantie_60_jours_utils.dart';

class GarantieBailleurBannerWidget extends StatefulWidget {
  final String? propertyId;
  final String label;
  final ValueChanged<bool>? onResolved;

  const GarantieBailleurBannerWidget({
    super.key,
    required this.propertyId,
    this.label = 'Frais de service bailleur offert',
    this.onResolved,
  });

  @override
  State<GarantieBailleurBannerWidget> createState() =>
      _GarantieBailleurBannerWidgetState();
}

class _GarantieBailleurBannerWidgetState
    extends State<GarantieBailleurBannerWidget> {
  late final Future<DateTime?> _createdAtFuture;
  bool? _lastNotifiedState;

  @override
  void initState() {
    super.initState();
    _createdAtFuture = _fetchCreatedAt(widget.propertyId);
  }

  Future<DateTime?> _fetchCreatedAt(String? propertyId) async {
    if (propertyId == null || propertyId.isEmpty) return null;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('proprietes')
          .doc(propertyId)
          .get();
      final ts = doc.data()?['createdAt'];
      if (ts is Timestamp) return ts.toDate();
    } catch (e) {
      debugPrint("Erreur lecture createdAt garantie bailleur: $e");
    }
    return null;
  }

  void _notifyIfChanged(bool isOfferte) {
    if (_lastNotifiedState == isOfferte) return;
    _lastNotifiedState = isOfferte;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onResolved?.call(isOfferte);
    });
  }

  @override
  Widget build(BuildContext context) {
    final delaiGarantie = context.select<ConfigService, int>(
      (config) => config.delaiGarantieBailleurJours,
    );

    if (delaiGarantie <= 0) {
      _notifyIfChanged(false);
      return const SizedBox.shrink();
    }

    return FutureBuilder<DateTime?>(
      future: _createdAtFuture,
      builder: (context, snapshot) {
        final isOfferte = Garantie60JoursUtils.isGarantieExpiree(
          snapshot.data,
          delaiJours: delaiGarantie,
        );
        _notifyIfChanged(isOfferte);

        if (!isOfferte) return const SizedBox.shrink();

        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.green.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.green.shade300),
          ),
          child: Row(
            children: [
              Icon(Icons.verified_outlined, color: Colors.green.shade800, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.green.shade900,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
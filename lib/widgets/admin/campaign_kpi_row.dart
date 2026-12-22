// lib/widgets/admin/campaign_kpi_row.dart
import 'package:flutter/material.dart';

class CampaignKpiRow extends StatelessWidget {
  final int totalCount;
  final int liveCount;
  final int scheduledCount;
  final int pausedOrEndedCount;

  const CampaignKpiRow({
    super.key,
    required this.totalCount,
    required this.liveCount,
    required this.scheduledCount,
    required this.pausedOrEndedCount,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        _KpiCard(
          label: 'Campagnes créées',
          value: '$totalCount',
          color: const Color(0xFF1E5D8F),
        ),
        _KpiCard(
          label: 'En diffusion',
          value: '$liveCount',
          color: Colors.green,
        ),
        _KpiCard(
          label: 'Programmées',
          value: '$scheduledCount',
          color: Colors.blue,
        ),
        _KpiCard(
          label: 'En pause / terminées',
          value: '$pausedOrEndedCount',
          color: Colors.orange,
        ),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _KpiCard({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 190,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }
}

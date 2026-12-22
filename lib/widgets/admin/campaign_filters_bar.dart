// lib/widgets/admin/campaign_filters_bar.dart

import 'package:flutter/material.dart';

class CampaignFiltersBar extends StatelessWidget {
  final String audienceFilter;
  final String statusFilter;
  final ValueChanged<String> onAudienceChanged;
  final ValueChanged<String> onStatusChanged;

  const CampaignFiltersBar({
    super.key,
    required this.audienceFilter,
    required this.statusFilter,
    required this.onAudienceChanged,
    required this.onStatusChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      children: [
        DropdownButton<String>(
          value: audienceFilter,
          items: const [
            DropdownMenuItem(
                value: 'all_filter', child: Text('Toutes audiences')),
            DropdownMenuItem(value: 'all', child: Text('all')),
            DropdownMenuItem(value: 'locataire', child: Text('locataire')),
            DropdownMenuItem(value: 'bailleur', child: Text('bailleur')),
          ],
          onChanged: (v) {
            if (v != null) onAudienceChanged(v);
          },
        ),
        DropdownButton<String>(
          value: statusFilter,
          items: const [
            DropdownMenuItem(value: 'all_filter', child: Text('Tous états')),
            DropdownMenuItem(
                value: 'En diffusion', child: Text('En diffusion')),
            DropdownMenuItem(value: 'Programmée', child: Text('Programmée')),
            DropdownMenuItem(value: 'En pause', child: Text('En pause')),
            DropdownMenuItem(value: 'Brouillon', child: Text('Brouillon')),
            DropdownMenuItem(value: 'Expirée', child: Text('Expirée')),
            DropdownMenuItem(value: 'Archivée', child: Text('Archivée')),
          ],
          onChanged: (v) {
            if (v != null) onStatusChanged(v);
          },
        ),
      ],
    );
  }
}

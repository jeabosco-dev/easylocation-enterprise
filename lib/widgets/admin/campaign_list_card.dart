// lib/widgets/admin/campaign_list_card.dart

import 'package:flutter/material.dart';

import '../../models/marketing_campaign_model.dart';

class CampaignListCard extends StatelessWidget {
  final List<MarketingCampaignModel> campaigns;
  final String Function(MarketingCampaignModel) stateLabelBuilder;
  final Color Function(String) stateColorBuilder;
  final void Function(MarketingCampaignModel, CampaignStatus) onStatusChange;
  final void Function(MarketingCampaignModel) onEdit;
  final void Function(MarketingCampaignModel) onDuplicate;

  const CampaignListCard({
    super.key,
    required this.campaigns,
    required this.stateLabelBuilder,
    required this.stateColorBuilder,
    required this.onStatusChange,
    required this.onEdit,
    required this.onDuplicate,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListView.separated(
        itemCount: campaigns.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final c = campaigns[index];
          final state = stateLabelBuilder(c);
          return ListTile(
            leading: c.imageUrl.isNotEmpty
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.network(
                      c.imageUrl,
                      width: 84,
                      height: 48,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          const Icon(Icons.broken_image),
                    ),
                  )
                : const Icon(Icons.image_not_supported),
            title: Text(
              '${c.title} (${c.name})',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              'Audience: ${c.audience.value} • Durée: ${c.displayDurationSeconds}s • Priorité: ${c.priority}',
            ),
            trailing: Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Chip(
                  label: Text(
                    state,
                    style: const TextStyle(color: Colors.white),
                  ),
                  backgroundColor: stateColorBuilder(state),
                ),
                IconButton(
                  tooltip: 'Publier',
                  icon: const Icon(Icons.play_arrow),
                  onPressed: () => onStatusChange(c, CampaignStatus.published),
                ),
                IconButton(
                  tooltip: 'Suspendre',
                  icon: const Icon(Icons.pause),
                  onPressed: () => onStatusChange(c, CampaignStatus.paused),
                ),
                IconButton(
                  tooltip: 'Modifier',
                  icon: const Icon(Icons.edit),
                  onPressed: () => onEdit(c),
                ),
                IconButton(
                  tooltip: 'Dupliquer',
                  icon: const Icon(Icons.copy),
                  onPressed: () => onDuplicate(c),
                ),
                IconButton(
                  tooltip: 'Archiver',
                  icon: const Icon(Icons.archive_outlined),
                  onPressed: () => onStatusChange(c, CampaignStatus.archived),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

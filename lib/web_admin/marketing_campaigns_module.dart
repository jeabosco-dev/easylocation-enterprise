// lib/web_admin/marketing_campaigns_module.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/marketing_campaign_model.dart';
import '../widgets/admin/campaign_editor_dialog.dart';
import '../widgets/admin/campaign_filters_bar.dart';
import '../widgets/admin/campaign_kpi_row.dart';
import '../widgets/admin/campaign_list_card.dart';

class MarketingCampaignsModule extends StatefulWidget {
  const MarketingCampaignsModule({super.key});

  @override
  State<MarketingCampaignsModule> createState() =>
      _MarketingCampaignsModuleState();
}

class _MarketingCampaignsModuleState extends State<MarketingCampaignsModule> {
  String _audienceFilter = 'all_filter';
  String _statusFilter = 'all_filter';

  CollectionReference<Map<String, dynamic>> get _collection =>
      FirebaseFirestore.instance
          .collection(MarketingCampaignModel.collectionName);

  DateTime _nowLubumbashi() => MarketingCampaignModel.nowInLubumbashi();

  DateTime _lubumbashiToUtc(DateTime localLubumbashi) {
    return DateTime.utc(
      localLubumbashi.year,
      localLubumbashi.month,
      localLubumbashi.day,
      localLubumbashi.hour,
      localLubumbashi.minute,
      localLubumbashi.second,
    ).subtract(const Duration(hours: 2));
  }

  String _effectiveStateLabel(MarketingCampaignModel c) {
    final now = _nowLubumbashi();
    if (c.status == CampaignStatus.archived) return 'Archivée';
    if (c.status == CampaignStatus.paused) return 'En pause';
    if (c.status == CampaignStatus.draft) return 'Brouillon';
    if (now.isBefore(c.startAt)) return 'Programmée';
    if (now.isAfter(c.endAt)) return 'Expirée';
    return 'En diffusion';
  }

  Color _stateColor(String label) {
    switch (label) {
      case 'En diffusion':
        return Colors.green;
      case 'Programmée':
        return Colors.blue;
      case 'En pause':
        return Colors.orange;
      case 'Brouillon':
        return Colors.grey;
      default:
        return Colors.redAccent;
    }
  }

  Future<void> _setStatus(
    MarketingCampaignModel campaign,
    CampaignStatus newStatus,
  ) async {
    await _collection.doc(campaign.id).update({
      'status': newStatus.value,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _duplicateCampaign(MarketingCampaignModel campaign) async {
    final now = _nowLubumbashi();
    await _collection.add({
      'name': '${campaign.name} (Copie)',
      'title': campaign.title,
      'description': campaign.description,
      'imageUrl': campaign.imageUrl,
      'audience': campaign.audience.value,
      'status': CampaignStatus.draft.value,
      'startAt': Timestamp.fromDate(_lubumbashiToUtc(now)),
      'endAt': Timestamp.fromDate(
        _lubumbashiToUtc(now.add(const Duration(days: 7))),
      ),
      'displayDurationSeconds': campaign.displayDurationSeconds,
      'priority': campaign.priority,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _openEditor({MarketingCampaignModel? existing}) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CampaignEditorDialog(
        collection: _collection,
        existing: existing,
        nowLubumbashi: _nowLubumbashi,
        lubumbashiToUtc: _lubumbashiToUtc,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _collection.snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Erreur : ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final allCampaigns = snapshot.data!.docs
              .map(MarketingCampaignModel.fromFirestore)
              .toList()
            ..sort((a, b) => b.priority.compareTo(a.priority));

          int liveCount = 0;
          int scheduledCount = 0;
          int pausedOrEndedCount = 0;
          for (final c in allCampaigns) {
            final state = _effectiveStateLabel(c);
            if (state == 'En diffusion') {
              liveCount++;
            } else if (state == 'Programmée') {
              scheduledCount++;
            } else {
              pausedOrEndedCount++;
            }
          }

          final filtered = allCampaigns.where((c) {
            final matchAudience = _audienceFilter == 'all_filter' ||
                c.audience.value == _audienceFilter;
            final state = _effectiveStateLabel(c);
            final matchStatus =
                _statusFilter == 'all_filter' || state == _statusFilter;
            return matchAudience && matchStatus;
          }).toList();

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Campagnes publicitaires',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Fuseau actif : Africa/Lubumbashi (UTC+2)',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _openEditor(),
                    icon: const Icon(Icons.add),
                    label: const Text('Nouvelle campagne'),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              CampaignKpiRow(
                totalCount: allCampaigns.length,
                liveCount: liveCount,
                scheduledCount: scheduledCount,
                pausedOrEndedCount: pausedOrEndedCount,
              ),
              const SizedBox(height: 18),
              CampaignFiltersBar(
                audienceFilter: _audienceFilter,
                statusFilter: _statusFilter,
                onAudienceChanged: (v) => setState(() => _audienceFilter = v),
                onStatusChanged: (v) => setState(() => _statusFilter = v),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: CampaignListCard(
                  campaigns: filtered,
                  stateLabelBuilder: _effectiveStateLabel,
                  stateColorBuilder: _stateColor,
                  onStatusChange: _setStatus,
                  onEdit: (c) => _openEditor(existing: c),
                  onDuplicate: _duplicateCampaign,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// lib/models/marketing_campaign_model.dart

import 'package:cloud_firestore/cloud_firestore.dart';

enum CampaignAudience {
  all,
  locataire,
  bailleur;

  String get value => name;

  static CampaignAudience fromString(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'locataire':
        return CampaignAudience.locataire;
      case 'bailleur':
        return CampaignAudience.bailleur;
      default:
        return CampaignAudience.all;
    }
  }
}

enum CampaignStatus {
  draft,
  published,
  paused,
  archived;

  String get value => name;

  static CampaignStatus fromString(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'published':
        return CampaignStatus.published;
      case 'paused':
        return CampaignStatus.paused;
      case 'archived':
        return CampaignStatus.archived;
      default:
        return CampaignStatus.draft;
    }
  }
}

class MarketingCampaignModel {
  static const String collectionName = 'marketing_campaigns';

  final String id;
  final String name;
  final String title;
  final String? description;
  final String imageUrl;
  final CampaignAudience audience;
  final CampaignStatus status;
  final DateTime startAt;
  final DateTime endAt;
  final int displayDurationSeconds;
  final int priority;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const MarketingCampaignModel({
    required this.id,
    required this.name,
    required this.title,
    this.description,
    required this.imageUrl,
    required this.audience,
    required this.status,
    required this.startAt,
    required this.endAt,
    required this.displayDurationSeconds,
    required this.priority,
    this.createdAt,
    this.updatedAt,
  });

  /// Heure actuelle dans le fuseau Africa/Lubumbashi (UTC+2, pas d'heure d'été).
  static DateTime nowInLubumbashi() {
    return DateTime.now().toUtc().add(const Duration(hours: 2));
  }

  /// Convertit un Timestamp Firestore en DateTime aligné sur UTC+2.
  static DateTime? _parseToLubumbashi(dynamic value) {
    if (value is Timestamp) {
      return value.toDate().toUtc().add(const Duration(hours: 2));
    }
    if (value is DateTime) {
      return value.toUtc().add(const Duration(hours: 2));
    }
    return null;
  }

  factory MarketingCampaignModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? <String, dynamic>{};
    final int rawDuration =
        (data['displayDurationSeconds'] as num?)?.toInt() ?? 5;
    final int safeDuration = rawDuration.clamp(3, 15).toInt();

    final DateTime fallbackStart = nowInLubumbashi();
    final DateTime fallbackEnd =
        fallbackStart.subtract(const Duration(days: 1));

    return MarketingCampaignModel(
      id: doc.id,
      name: (data['name'] as String?)?.trim() ?? '',
      title: (data['title'] as String?)?.trim() ?? '',
      description: (data['description'] as String?)?.trim(),
      imageUrl: (data['imageUrl'] as String?)?.trim() ?? '',
      audience: CampaignAudience.fromString(data['audience'] as String?),
      status: CampaignStatus.fromString(data['status'] as String?),
      startAt: _parseToLubumbashi(data['startAt']) ?? fallbackStart,
      endAt: _parseToLubumbashi(data['endAt']) ?? fallbackEnd,
      displayDurationSeconds: safeDuration,
      priority: (data['priority'] as num?)?.toInt() ?? 0,
      createdAt: _parseToLubumbashi(data['createdAt']),
      updatedAt: _parseToLubumbashi(data['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'title': title,
      'description': description,
      'imageUrl': imageUrl,
      'audience': audience.value,
      'status': status.value,
      'startAt': Timestamp.fromDate(startAt.toUtc()),
      'endAt': Timestamp.fromDate(endAt.toUtc()),
      'displayDurationSeconds': displayDurationSeconds.clamp(3, 15),
      'priority': priority,
      'createdAt': createdAt != null
          ? Timestamp.fromDate(createdAt!.toUtc())
          : FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  /// Vérifie si la campagne peut être affichée pour [targetAudience] à l'instant [now].
  bool isEligibleFor(
    CampaignAudience targetAudience, {
    DateTime? now,
  }) {
    if (status != CampaignStatus.published) return false;
    if (imageUrl.isEmpty) return false;

    final bool audienceMatches =
        audience == CampaignAudience.all || audience == targetAudience;
    if (!audienceMatches) return false;

    final DateTime referenceNow = now ?? nowInLubumbashi();
    final bool inWindow =
        !referenceNow.isBefore(startAt) && !referenceNow.isAfter(endAt);
    return inWindow;
  }
}

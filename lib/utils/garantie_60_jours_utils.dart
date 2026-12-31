// lib/utils/garantie_60_jours_utils.dart
class Garantie60JoursUtils {
  static const int delaiGarantieJoursDefaut = 60;

  static int? joursEcoules(DateTime? createdAt, {DateTime? referenceDate}) {
    if (createdAt == null) return null;
    final now = referenceDate ?? DateTime.now();
    final diff = now.difference(createdAt).inDays;
    return diff < 0 ? 0 : diff;
  }

  static bool isGarantieExpiree(
    DateTime? createdAt, {
    int delaiJours = delaiGarantieJoursDefaut,
    DateTime? referenceDate,
  }) {
    final days = joursEcoules(createdAt, referenceDate: referenceDate);
    if (days == null) return false;
    final seuil = delaiJours <= 0 ? delaiGarantieJoursDefaut : delaiJours;
    return days >= seuil;
  }
}
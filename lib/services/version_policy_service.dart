import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Niveaux de mise à jour décidés par la politique EasyLocation
enum AppUpdateLevel {
  none, // Application à jour
  optional, // Mise à jour ordinaire (currentBuild < latest_build)
  recommended, // Mise à jour importante (currentBuild < recommended_build)
  critical, // Mise à jour critique / obligatoire (currentBuild < min_required_build)
}

class VersionPolicyService {
  static const String defaultUpdateTitle =
      'Mise à jour EasyLocation disponible';
  static const String defaultUpdateMessage =
      'Une nouvelle version d’EasyLocation est disponible. '
      'Vérifiez votre connexion (le téléchargement consomme des données mobiles).';

  int _currentBuildNumber = 0;
  String _currentVersionName = '';

  int _minRequiredBuild = 0;
  int _recommendedBuild = 0;
  int _latestBuild = 0;
  String _updateTitle = defaultUpdateTitle;
  String _updateMessage = defaultUpdateMessage;

  int get currentBuildNumber => _currentBuildNumber;
  String get currentVersionName => _currentVersionName;

  int get minRequiredBuild => _minRequiredBuild;
  int get recommendedBuild => _recommendedBuild;
  int get latestBuild => _latestBuild;

  String get updateTitle => _updateTitle;
  String get updateMessage => _updateMessage;

  /// Lit uniquement la version et le numéro de build installés sur l'appareil.
  Future<void> loadLocalVersion() async {
    try {
      final PackageInfo packageInfo = await PackageInfo.fromPlatform();
      _currentVersionName = packageInfo.version;
      _currentBuildNumber = int.tryParse(packageInfo.buildNumber) ?? 0;
    } catch (e) {
      debugPrint('⚠️ VersionPolicyService PackageInfo error : $e');
      _currentBuildNumber = 0;
    }
  }

  /// Applique la map `app_update` issue de `settings/app_config` dans Firestore,
  /// avec repli sûr si la map ou certains champs sont absents.
  void applyFirestorePolicy(Map<String, dynamic>? appUpdate) {
    if (appUpdate == null) {
      _minRequiredBuild = 0;
      _recommendedBuild = 0;
      _latestBuild = 0;
      _updateTitle = defaultUpdateTitle;
      _updateMessage = defaultUpdateMessage;
      return;
    }

    _minRequiredBuild = (appUpdate['min_required_build'] as num?)?.toInt() ?? 0;
    _recommendedBuild = (appUpdate['recommended_build'] as num?)?.toInt() ?? 0;
    _latestBuild = (appUpdate['latest_build'] as num?)?.toInt() ?? 0;

    final String rawTitle = (appUpdate['update_title'] ?? '').toString().trim();
    final String rawMessage =
        (appUpdate['update_message'] ?? '').toString().trim();

    _updateTitle = rawTitle.isNotEmpty ? rawTitle : defaultUpdateTitle;
    _updateMessage = rawMessage.isNotEmpty ? rawMessage : defaultUpdateMessage;

    debugPrint(
      '✅ Politique Firestore chargée | Local: $_currentBuildNumber | '
      'Min: $_minRequiredBuild | Rec: $_recommendedBuild | Latest: $_latestBuild',
    );
  }

  /// Compatibilité si un appelant invoque encore `init()`.
  Future<void> init({Map<String, dynamic>? appUpdate}) async {
    await loadLocalVersion();
    applyFirestorePolicy(appUpdate);
  }

  AppUpdateLevel evaluateUpdateLevel() {
    if (_currentBuildNumber <= 0) {
      return AppUpdateLevel.none;
    }
    if (_minRequiredBuild > 0 && _currentBuildNumber < _minRequiredBuild) {
      return AppUpdateLevel.critical;
    }
    if (_recommendedBuild > 0 && _currentBuildNumber < _recommendedBuild) {
      return AppUpdateLevel.recommended;
    }
    if (_latestBuild > 0 && _currentBuildNumber < _latestBuild) {
      return AppUpdateLevel.optional;
    }
    return AppUpdateLevel.none;
  }
}

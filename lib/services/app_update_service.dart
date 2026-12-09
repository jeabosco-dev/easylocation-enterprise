import 'package:flutter/foundation.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:url_launcher/url_launcher.dart';
import 'version_policy_service.dart';

class AppUpdateService {
  static const String playStoreUrl =
      'https://play.google.com/store/apps/details?id=com.easylocation.app';

  bool get isAndroidNative =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Écoute l'état d'installation Google Play (utile pour détecter InstallStatus.downloaded).
  Stream<InstallStatus> watchInstallStatus() {
    if (!isAndroidNative) {
      return const Stream<InstallStatus>.empty();
    }
    return InAppUpdate.installUpdateListener;
  }

  /// Vérifie auprès de Google Play si une mise à jour est techniquement disponible
  /// et correspond au niveau décidé par la politique Remote Config.
  Future<bool> isPlayUpdateAvailable(AppUpdateLevel level) async {
    if (!isAndroidNative || level == AppUpdateLevel.none) {
      return false;
    }

    try {
      final AppUpdateInfo info = await InAppUpdate.checkForUpdate();
      if (info.updateAvailability != UpdateAvailability.updateAvailable) {
        return false;
      }

      if (level == AppUpdateLevel.critical) {
        return info.immediateUpdateAllowed;
      }

      return info.flexibleUpdateAllowed;
    } catch (e) {
      // En cas d'erreur Play Store (appareil hors ligne, build non issu du Store, etc.),
      // on n'interrompt pas l'utilisateur de manière imprévue.
      debugPrint('⚠️ AppUpdateService.isPlayUpdateAvailable error : $e');
      return false;
    }
  }

  /// Lance une mise à jour critique (mode immédiat bloquant via Google Play).
  /// Retourne true si l'installation a été acceptée/lancée, false sinon.
  Future<bool> triggerCriticalUpdate() async {
    if (!isAndroidNative) return false;

    try {
      final AppUpdateInfo info = await InAppUpdate.checkForUpdate();
      if (info.updateAvailability == UpdateAvailability.updateAvailable &&
          info.immediateUpdateAllowed) {
        final AppUpdateResult result =
            await InAppUpdate.performImmediateUpdate();
        debugPrint('ℹ️ Immediate update result : $result');
        return result == AppUpdateResult.success;
      }
    } catch (e) {
      debugPrint('⚠️ AppUpdateService.triggerCriticalUpdate error : $e');
    }

    // Repli : ouvrir directement la fiche EasyLocation sur Google Play
    await openPlayStoreListing();
    return false;
  }

  /// Démarre uniquement le téléchargement flexible en arrière-plan après consentement.
  /// Retourne true si le téléchargement a bien été lancé.
  Future<bool> startFlexibleUpdate() async {
    if (!isAndroidNative) return false;

    try {
      final AppUpdateInfo info = await InAppUpdate.checkForUpdate();
      if (info.updateAvailability == UpdateAvailability.updateAvailable &&
          info.flexibleUpdateAllowed) {
        final AppUpdateResult result = await InAppUpdate.startFlexibleUpdate();
        debugPrint('ℹ️ Flexible update start result : $result');
        return result == AppUpdateResult.success;
      }
    } catch (e) {
      debugPrint('⚠️ AppUpdateService.startFlexibleUpdate error : $e');
    }

    return false;
  }

  /// Finalise l'installation d'une mise à jour flexible une fois InstallStatus.downloaded atteint.
  Future<bool> completeFlexibleUpdate() async {
    if (!isAndroidNative) return false;

    try {
      await InAppUpdate.completeFlexibleUpdate();
      debugPrint('✅ Flexible update completed.');
      return true;
    } catch (e) {
      debugPrint('⚠️ AppUpdateService.completeFlexibleUpdate error : $e');
      return false;
    }
  }

  /// Ouvre la page officielle d'EasyLocation sur Google Play en dernier recours.
  Future<void> openPlayStoreListing() async {
    final Uri uri = Uri.parse(playStoreUrl);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('⚠️ Impossible d’ouvrir Google Play : $e');
    }
  }
}

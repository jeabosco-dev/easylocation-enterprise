import 'dart:async';
import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';
import '../services/app_update_service.dart';
import '../services/version_policy_service.dart';

class UpdatePromptDialog extends StatefulWidget {
  final AppUpdateLevel level;
  final String title;
  final String message;
  final AppUpdateService updateService;

  const UpdatePromptDialog({
    super.key,
    required this.level,
    required this.title,
    required this.message,
    required this.updateService,
  });

  static Future<void> show({
    required BuildContext context,
    required AppUpdateLevel level,
    required String title,
    required String message,
    AppUpdateService? updateService,
  }) async {
    if (level == AppUpdateLevel.none) return;

    final bool isCritical = level == AppUpdateLevel.critical;

    await showDialog<void>(
      context: context,
      barrierDismissible: !isCritical,
      builder: (BuildContext dialogContext) {
        return UpdatePromptDialog(
          level: level,
          title: title,
          message: message,
          updateService: updateService ?? AppUpdateService(),
        );
      },
    );
  }

  @override
  State<UpdatePromptDialog> createState() => _UpdatePromptDialogState();
}

class _UpdatePromptDialogState extends State<UpdatePromptDialog> {
  StreamSubscription<InstallStatus>? _installSubscription;
  bool _isProcessing = false;
  bool _isDownloading = false;
  bool _isDownloaded = false;
  String? _statusNote;

  bool get _isCritical => widget.level == AppUpdateLevel.critical;

  @override
  void initState() {
    super.initState();
    if (!_isCritical) {
      _installSubscription = widget.updateService.watchInstallStatus().listen(
        (InstallStatus status) {
          if (!mounted) return;
          if (status == InstallStatus.downloading) {
            setState(() {
              _isDownloading = true;
              _statusNote = 'Téléchargement en cours en arrière-plan...';
            });
          } else if (status == InstallStatus.downloaded) {
            setState(() {
              _isDownloading = false;
              _isDownloaded = true;
              _isProcessing = false;
              _statusNote = 'Téléchargement terminé. Prêt pour l’installation.';
            });
          } else if (status == InstallStatus.failed ||
              status == InstallStatus.canceled) {
            setState(() {
              _isDownloading = false;
              _isProcessing = false;
              _statusNote = 'Le téléchargement n’a pas abouti.';
            });
          }
        },
      );
    }
  }

  @override
  void dispose() {
    _installSubscription?.cancel();
    super.dispose();
  }

  String get _badgeLabel {
    switch (widget.level) {
      case AppUpdateLevel.critical:
        return 'Mise à jour obligatoire';
      case AppUpdateLevel.recommended:
        return 'Mise à jour recommandée';
      case AppUpdateLevel.optional:
        return 'Nouvelle version disponible';
      case AppUpdateLevel.none:
        return '';
    }
  }

  Color get _badgeColor {
    switch (widget.level) {
      case AppUpdateLevel.critical:
        return Colors.red.shade700;
      case AppUpdateLevel.recommended:
        return Colors.orange.shade800;
      case AppUpdateLevel.optional:
      case AppUpdateLevel.none:
        return const Color(0xFF1E5D8F);
    }
  }

  Future<void> _handleUpdatePressed() async {
    if (_isProcessing) return;

    if (_isDownloaded) {
      setState(() {
        _isProcessing = true;
      });
      await widget.updateService.completeFlexibleUpdate();
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
      return;
    }

    setState(() {
      _isProcessing = true;
      _statusNote = null;
    });

    if (_isCritical) {
      final bool succeeded = await widget.updateService.triggerCriticalUpdate();
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
      });
      if (succeeded && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else if (!succeeded) {
        setState(() {
          _statusNote =
              'Cette version est requise pour continuer à utiliser EasyLocation.';
        });
      }
      return;
    }

    final bool started = await widget.updateService.startFlexibleUpdate();
    if (!mounted) return;

    setState(() {
      _isProcessing = false;
      _isDownloading = started;
      if (!started && !_isDownloaded) {
        _statusNote = 'Mise à jour indisponible via Play Store pour le moment.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopScope(
      canPop: !_isCritical && !_isProcessing,
      child: AlertDialog(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _badgeColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                _badgeLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: _badgeColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              widget.title.isNotEmpty
                  ? widget.title
                  : 'Mise à jour EasyLocation',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.message,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade200),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.data_usage_rounded,
                      size: 18,
                      color: Colors.amber.shade900,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Données mobiles : le téléchargement s’effectue via '
                        'Google Play et peut consommer de votre forfait internet.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.amber.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_statusNote != null) ...[
                const SizedBox(height: 10),
                Text(
                  _statusNote!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: _isCritical && !_isDownloaded
                        ? Colors.red.shade700
                        : const Color(0xFF1E5D8F),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          if (!_isCritical)
            TextButton(
              onPressed: _isProcessing
                  ? null
                  : () {
                      Navigator.of(context).pop();
                    },
              child: const Text('Plus tard'),
            ),
          if (_isCritical)
            TextButton(
              onPressed: _isProcessing
                  ? null
                  : () async {
                      await widget.updateService.openPlayStoreListing();
                    },
              child: const Text('Ouvrir Play Store'),
            ),
          FilledButton(
            onPressed: _isProcessing ? null : _handleUpdatePressed,
            child: _isProcessing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    _isDownloaded
                        ? 'Installer et redémarrer'
                        : _isDownloading
                            ? 'Téléchargement...'
                            : 'Mettre à jour maintenant',
                  ),
          ),
        ],
      ),
    );
  }
}

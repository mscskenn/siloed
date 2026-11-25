import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../domain/settings_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/back_button_labeled.dart';
import '../common/info_box.dart';
import '../common/primary_button.dart';
import '../common/secondary_button.dart';
import '../common/warn_box.dart';
import '../library/library_format.dart';
import '../unlock/session_controller.dart';
import 'backup_ports.dart';

enum _BackupOutcome { none, saved, cancelled, failed, locked }

/// Screen for creating an encrypted `.siloed` backup file and saving it to
/// phone/USB storage or sharing it to another device.
class BackupScreen extends StatefulWidget {
  const BackupScreen({
    super.key,
    required this.session,
    this.backupPort = const PluginBackupFilePort(),
  });

  final SessionController session;
  final BackupFilePort backupPort;

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  static int _runSeq = 0;

  int? _lastBackupMs;
  bool _loadedStatus = false;
  bool _busy = false;
  double? _progress;
  _BackupOutcome _outcome = _BackupOutcome.none;

  bool _alive(Object? services) =>
      mounted &&
      widget.session.isUnlocked &&
      identical(widget.session.services, services);

  @override
  void initState() {
    super.initState();
    unawaited(_loadStatus());
  }

  Future<void> _loadStatus() async {
    final services = widget.session.services;
    final vault = widget.session.vault;
    if (services == null || vault == null) return;
    try {
      final s = await SettingsRepository(vault).load();
      if (!_alive(services)) return;
      setState(() {
        _lastBackupMs = s.lastBackupMs;
        _loadedStatus = true;
      });
    } catch (e) {
      debugPrint('Could not read lastBackupMs (${e.runtimeType})');
    }
  }

  Future<void> _runBackup({required bool share}) async {
    if (_busy) return;
    final services = widget.session.services;
    final backupService = widget.session.newBackupService();
    if (services == null || backupService == null) {
      setState(() => _outcome = _BackupOutcome.locked);
      return;
    }

    setState(() {
      _busy = true;
      _progress = 0.0;
      _outcome = _BackupOutcome.none;
    });

    final cacheBase = backupCacheDir(widget.session.cacheDir);
    Directory? runDir;
    try {
      if (!cacheBase.existsSync()) cacheBase.createSync(recursive: true);
      final name = suggestedBackupFileName(
        DateTime.fromMillisecondsSinceEpoch(widget.session.nowMs()),
      );
      runDir = Directory(
        '${cacheBase.path}${Platform.pathSeparator}'
        'run_${DateTime.now().microsecondsSinceEpoch}_${++_runSeq}',
      )..createSync(recursive: true);
      final tempFile = File('${runDir.path}${Platform.pathSeparator}$name');

      await backupService.create(
        tempFile,
        updateLastBackup: false,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (!_alive(services)) {
        if (mounted) setState(() => _outcome = _BackupOutcome.locked);
        return;
      }

      final bool saved;
      if (share) {
        saved = await widget.backupPort.shareBackupFile(
          sourceFile: tempFile,
          suggestedName: name,
          cacheDir: widget.session.cacheDir,
          runExternal: widget.session.duringExternalActivity,
        );
      } else {
        saved = await widget.backupPort.saveBackupFile(
          sourceFile: tempFile,
          suggestedName: name,
          runExternal: widget.session.duringExternalActivity,
        );
      }

      if (!_alive(services)) {
        if (mounted) setState(() => _outcome = _BackupOutcome.locked);
        return;
      }

      if (saved) {
        await backupService.markBackupComplete();
        if (!_alive(services)) return;
        await _loadStatus();
        if (mounted) setState(() => _outcome = _BackupOutcome.saved);
      } else {
        if (mounted) setState(() => _outcome = _BackupOutcome.cancelled);
      }
    } catch (e) {
      debugPrint('Backup failed (${e.runtimeType})');
      if (mounted) {
        setState(() {
          _outcome = _alive(services)
              ? _BackupOutcome.failed
              : _BackupOutcome.locked;
        });
      }
    } finally {
      if (runDir != null) {
        try {
          if (runDir.existsSync()) runDir.deleteSync(recursive: true);
        } catch (e) {
          debugPrint('Could not delete backup temp folder (${e.runtimeType})');
        }
      }
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final ms = _lastBackupMs;
    final statusText = ms == null
        ? l10n.lastBackupNever
        : l10n.lastBackupOn(formatDocDate(locale, ms));
    final statusStyle = ms == null
        ? AppText.bodyStrong.copyWith(color: AppColors.warnInk)
        : AppText.body.copyWith(color: AppColors.inkMuted);

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.border)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BackButtonLabeled(
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Semantics(
                        header: true,
                        child: Text(
                          l10n.backupTitle,
                          style: AppText.pageTitle.copyWith(fontSize: 26),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InfoBox(child: Text(l10n.backupBody)),
                    const SizedBox(height: 16),
                    if (_loadedStatus) ...[
                      Text(statusText, style: statusStyle),
                      const SizedBox(height: 18),
                    ],
                    if (_busy) ...[
                      LinearProgressIndicator(
                        value: _progress,
                        color: AppColors.green,
                        backgroundColor: AppColors.panel,
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        l10n.backupWorking,
                        style: AppText.caption.copyWith(color: AppColors.ink),
                      ),
                      const SizedBox(height: 18),
                    ],
                    if (_outcome == _BackupOutcome.saved) ...[
                      InfoBox(child: Text(l10n.backupSaved)),
                      const SizedBox(height: 18),
                    ] else if (_outcome == _BackupOutcome.cancelled) ...[
                      InfoBox(child: Text(l10n.backupCancelled)),
                      const SizedBox(height: 18),
                    ] else if (_outcome == _BackupOutcome.failed) ...[
                      WarnBox(showIcon: true, child: Text(l10n.backupFailed)),
                      const SizedBox(height: 18),
                    ] else if (_outcome == _BackupOutcome.locked) ...[
                      WarnBox(showIcon: true, child: Text(l10n.notSavedLocked)),
                      const SizedBox(height: 18),
                    ],
                    PrimaryButton(
                      label: _busy ? l10n.pleaseWait : l10n.backupSaveToFiles,
                      icon: _busy ? null : Icons.save_alt_rounded,
                      onPressed: _busy ? null : () => _runBackup(share: false),
                    ),
                    const SizedBox(height: 12),
                    SecondaryButton(
                      label: l10n.backupShareFile,
                      icon: Icons.ios_share_rounded,
                      height: 54,
                      onPressed: _busy ? null : () => _runBackup(share: true),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

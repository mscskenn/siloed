import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../domain/settings_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../backup/backup_box.dart';
import '../backup/backup_ports.dart';
import '../backup/backup_screen.dart';
import '../backup/restore_screen.dart';
import '../common/app_dialog.dart';
import '../common/back_button_labeled.dart';
import '../common/info_box.dart';
import '../common/secondary_button.dart';
import '../common/segmented_choice.dart';
import '../common/settings_list.dart';
import '../document_view/trash_screen.dart';
import '../export/export_ports.dart';
import '../unlock/session_controller.dart';
import 'categories_screen.dart';
import 'change_password_screen.dart';
import 'fingerprint_setting.dart';
import 'new_recovery_key_screen.dart';

/// Full Settings screen (handoff 6.9):
/// 1. Language · Wika (English | Tagalog, heading always bilingual)
/// 2. Show and sort documents by (Date on the document / Date added to the app)
/// 3. Security (fingerprint when supported, Lock when not used for, Change
///    master password, Print a new recovery key)
/// 4. Backup (status, Make a backup now, Restore from a backup)
/// 5. Kinds of documents & Trash rows
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.session,
    this.backupPort = const PluginBackupFilePort(),
    this.printer = const PluginPrintPort(),
  });

  final SessionController session;
  final BackupFilePort backupPort;
  final PrintPort printer;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  AppSettings? _settings;
  int? _trashCount;
  bool _fingerprintAvailable = false;
  String? _notice;

  bool _alive(Object? services) =>
      mounted &&
      widget.session.isUnlocked &&
      identical(widget.session.services, services);

  @override
  void initState() {
    super.initState();
    unawaited(_checkFingerprint());
    unawaited(_load());
  }

  Future<void> _checkFingerprint() async {
    final ok = await widget.session.fingerprintAvailable();
    if (mounted && ok != _fingerprintAvailable) {
      setState(() => _fingerprintAvailable = ok);
    }
  }

  Future<void> _load() async {
    final services = widget.session.services;
    final vault = widget.session.vault;
    if (services == null || vault == null) return;
    try {
      final results = await Future.wait<Object?>([
        SettingsRepository(vault).load(),
        services.docs.loadAll(),
      ]);
      if (!_alive(services)) return;
      final settings = results[0]! as AppSettings;
      final docs = results[1]! as List<KeeperDocument>;
      setState(() {
        _settings = settings;
        _trashCount = docs.where((d) => d.isTrashed).length;
      });
    } catch (e) {
      debugPrint('Loading settings failed (${e.runtimeType})');
    }
  }

  Future<void> _setLanguage(String code) async {
    try {
      await widget.session.setLanguage(code);
    } catch (e) {
      debugPrint('Saving language failed (${e.runtimeType})');
    }
  }

  Future<void> _setLargeText(bool large) async {
    try {
      await widget.session.setLargeText(large);
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('Saving text size failed (${e.runtimeType})');
    }
  }

  Future<void> _saveSettings(void Function(AppSettings s) change) async {
    final services = widget.session.services;
    final vault = widget.session.vault;
    if (services == null || vault == null) return;
    final repo = SettingsRepository(vault, nowMs: widget.session.nowMs);
    final cur = _settings ?? await repo.load();
    if (!_alive(services)) return;
    change(cur);
    setState(() => _settings = cur);
    try {
      await repo.save(cur);
    } catch (e) {
      debugPrint('Saving settings failed (${e.runtimeType})');
    }
  }

  Future<void> _setDateBasis(DateBasis basis) async {
    if (_settings?.dateBasis == basis) return;
    await _saveSettings((s) => s.dateBasis = basis);
  }

  Future<void> _pickAutoLock() async {
    final cur = _settings?.autoLockSeconds ?? AppSettings.defaultAutoLockSeconds;
    final picked = await showDialog<int>(
      context: context,
      barrierColor: AppTheme.barrier,
      builder: (context) => _AutoLockDialog(currentSeconds: cur),
    );
    if (picked == null || !mounted) return;
    widget.session.setAutoLockSeconds(picked);
    await _saveSettings((s) => s.autoLockSeconds = picked);
  }

  Future<void> _openChangePassword() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ChangePasswordScreen(session: widget.session),
      ),
    );
    if (changed == true && mounted) {
      setState(() => _notice = AppLocalizations.of(context).passwordChanged);
    }
  }

  Future<void> _openNewRecoveryKey() async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => NewRecoveryKeyScreen(
          session: widget.session,
          printer: widget.printer,
        ),
      ),
    );
    if (updated == true && mounted) {
      setState(() => _notice = AppLocalizations.of(context).recoveryKeyUpdated);
    }
  }

  Future<void> _openBackup() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => BackupScreen(
          session: widget.session,
          backupPort: widget.backupPort,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _openRestore() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RestoreScreen(
          session: widget.session,
          backupPort: widget.backupPort,
          replacingExisting: true,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _openCategories() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CategoriesScreen(session: widget.session),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _openTrash() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TrashScreen(session: widget.session),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode == 'tl'
        ? 'tl'
        : 'en';
    final settings = _settings;
    final basis = settings?.dateBasis ?? DateBasis.documentDate;
    final autoLockSecs =
        settings?.autoLockSeconds ?? AppSettings.defaultAutoLockSeconds;
    final trashCount = _trashCount;
    final trashText = trashCount == null ? null : l10n.docCount(trashCount);
    final kindText = settings == null
        ? null
        : l10n.kindCount(settings.categories.length);
    final showFp = _fingerprintAvailable || widget.session.fingerprintEnabled;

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
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Semantics(
                        header: true,
                        child: Text(
                          l10n.settings,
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
                    if (_notice != null) ...[
                      InfoBox(child: Text(_notice!)),
                      const SizedBox(height: 18),
                    ],
                    // 1. Language · Wika
                    Semantics(
                      header: true,
                      child: Text(l10n.languageHeading, style: AppText.section),
                    ),
                    const SizedBox(height: 10),
                    SegmentedChoice<String>(
                      options: {
                        'en': l10n.langEnglish,
                        'tl': l10n.langTagalog,
                      },
                      selected: lang,
                      onChanged: _setLanguage,
                      height: 52,
                    ),
                    const SizedBox(height: 22),

                    // 2. Text size (1.0x / 1.3x)
                    Semantics(
                      header: true,
                      child: Text(l10n.textSizeHeading, style: AppText.section),
                    ),
                    const SizedBox(height: 10),
                    SegmentedChoice<bool>(
                      options: {
                        false: l10n.textSizeNormal,
                        true: l10n.textSizeLarge,
                      },
                      selected: widget.session.largeText,
                      onChanged: _setLargeText,
                      height: 52,
                    ),
                    const SizedBox(height: 6),
                    Text(l10n.textSizeHelper, style: AppText.caption),
                    const SizedBox(height: 22),

                    // 3. Show and sort documents by
                    Semantics(
                      header: true,
                      child: Text(l10n.sortHeading, style: AppText.section),
                    ),
                    const SizedBox(height: 10),
                    SettingsList(
                      children: [
                        _RadioRow(
                          label: l10n.sortDateOnDoc,
                          helper: l10n.sortDateOnDocHelp,
                          selected: basis == DateBasis.documentDate,
                          onTap: () => unawaited(
                            _setDateBasis(DateBasis.documentDate),
                          ),
                        ),
                        _RadioRow(
                          label: l10n.sortDateAdded,
                          selected: basis == DateBasis.dateAdded,
                          onTap: () => unawaited(
                            _setDateBasis(DateBasis.dateAdded),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),

                    // 3. Security
                    Semantics(
                      header: true,
                      child: Text(l10n.security, style: AppText.section),
                    ),
                    const SizedBox(height: 10),
                    SettingsList(
                      children: [
                        if (showFp)
                          FingerprintSetting(
                            session: widget.session,
                            available: _fingerprintAvailable,
                          ),
                        _ActionRow(
                          label: l10n.lockAfter,
                          valueText: formatAutoLock(l10n, autoLockSecs),
                          valueGreen: true,
                          showChevron: false,
                          onTap: _pickAutoLock,
                        ),
                        _ActionRow(
                          label: l10n.changePassword,
                          onTap: _openChangePassword,
                        ),
                        _ActionRow(
                          label: l10n.printNewKey,
                          onTap: _openNewRecoveryKey,
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),

                    // 4. Backup
                    BackupBox(
                      lastBackupMs: settings?.lastBackupMs,
                      onMakeBackup: _openBackup,
                      onRestoreBackup: _openRestore,
                    ),
                    const SizedBox(height: 22),

                    // 5. Kinds of documents & Trash
                    SettingsList(
                      children: [
                        _ActionRow(
                          label: l10n.documentKinds,
                          valueText: kindText,
                          onTap: _openCategories,
                        ),
                        _ActionRow(
                          label: l10n.trash,
                          valueText: trashText,
                          onTap: _openTrash,
                        ),
                      ],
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

/// Human-readable label for an auto-lock timeout in seconds.
String formatAutoLock(AppLocalizations l10n, int seconds) => switch (seconds) {
  30 => l10n.autoLock30s,
  60 => l10n.autoLock1m,
  180 => l10n.autoLock3m,
  300 => l10n.autoLock5m,
  _ => l10n.autoLockCustomSeconds(seconds),
};

class _RadioRow extends StatelessWidget {
  const _RadioRow({
    required this.label,
    required this.selected,
    required this.onTap,
    this.helper,
  });

  final String label;
  final String? helper;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      button: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          color: selected ? AppColors.greenTintLight : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _RadioCircle(selected: selected),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label, style: AppText.bodyStrong),
                    if (helper != null) ...[
                      const SizedBox(height: 2),
                      Text(helper!, style: AppText.caption),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RadioCircle extends StatelessWidget {
  const _RadioCircle({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? AppColors.green : AppColors.borderStrong,
            width: 2,
          ),
        ),
        alignment: Alignment.center,
        child: selected
            ? Container(
                width: 12,
                height: 12,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.green,
                ),
              )
            : null,
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.label,
    required this.onTap,
    this.valueText,
    this.valueGreen = false,
    this.showChevron = true,
  });

  final String label;
  final String? valueText;
  final bool valueGreen;
  final bool showChevron;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semanticsLabel = valueText == null ? label : '$label, $valueText';
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: semanticsLabel,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                Expanded(child: Text(label, style: AppText.bodyStrong)),
                if (valueText != null) ...[
                  const SizedBox(width: 8),
                  Text(
                    valueText!,
                    style: valueGreen
                        ? AppText.bodyStrong.copyWith(
                            color: AppColors.green,
                            fontSize: 16,
                          )
                        : AppText.caption.copyWith(color: AppColors.inkMuted),
                    textAlign: TextAlign.end,
                  ),
                ],
                if (showChevron) ...[
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.inkMuted,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AutoLockDialog extends StatelessWidget {
  const _AutoLockDialog({required this.currentSeconds});
  final int currentSeconds;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppDialog(
      icon: Icons.timer_outlined,
      iconBackground: AppColors.greenTint,
      iconColor: AppColors.greenDark,
      title: l10n.lockAfter,
      content: [
        SettingsList(
          children: [
            for (final secs in AppSettings.autoLockOptionsSeconds)
              _RadioRow(
                label: formatAutoLock(l10n, secs),
                selected: secs == currentSeconds,
                onTap: () => Navigator.of(context).pop(secs),
              ),
          ],
        ),
      ],
      actions: [
        SecondaryButton(
          label: l10n.cancel,
          height: 56,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

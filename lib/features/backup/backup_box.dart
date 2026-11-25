import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/plain_text_button.dart';
import '../common/secondary_button.dart';
import '../library/library_format.dart';

/// Settings Backup section (handoff 6.9 #4): explanation, last-backup status
/// ("Last backup: never" in bold warnInk, or "Last backup: Nov 25, 2026" in
/// inkMuted), "Make a backup now" secondary button, and "Restore from a backup"
/// text button.
class BackupBox extends StatelessWidget {
  const BackupBox({
    super.key,
    required this.lastBackupMs,
    required this.onMakeBackup,
    required this.onRestoreBackup,
  });

  final int? lastBackupMs;
  final VoidCallback onMakeBackup;
  final VoidCallback onRestoreBackup;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final ms = lastBackupMs;
    final statusText = ms == null
        ? l10n.lastBackupNever
        : l10n.lastBackupOn(formatDocDate(locale, ms));
    final statusStyle = ms == null
        ? AppText.bodyStrong.copyWith(color: AppColors.warnInk, fontSize: 16)
        : AppText.body.copyWith(color: AppColors.inkMuted, fontSize: 16);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.backup, style: AppText.section),
        ),
        const SizedBox(height: 10),
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border, width: 1.5),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.backupBody,
                  style: AppText.body.copyWith(
                    fontSize: 16,
                    color: AppColors.inkMuted,
                  ),
                ),
                const SizedBox(height: 10),
                Text(statusText, style: statusStyle),
                const SizedBox(height: 12),
                SecondaryButton(
                  label: l10n.makeBackup,
                  height: 52,
                  onPressed: onMakeBackup,
                ),
                const SizedBox(height: 4),
                Center(
                  child: PlainTextButton(
                    label: l10n.restoreBackup,
                    onPressed: onRestoreBackup,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

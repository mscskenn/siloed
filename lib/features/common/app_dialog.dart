import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import 'danger_button.dart';
import 'primary_button.dart';

/// The dialog of the design (handoff 4): [AppColors.paper] fill, radius 20,
/// padding 22/20/20, a 52 dp circle with a 26 dp icon at the top left, the
/// title, the [content], then the [actions] stacked full width with a 10 dp
/// gap. 16 dp between icon, title, content and actions. Scrolls at large text.
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.icon,
    required this.title,
    this.iconBackground = AppColors.warnBg,
    this.iconColor = AppColors.warnInk,
    this.content = const <Widget>[],
    required this.actions,
  });

  final IconData icon;
  final String title;
  final Color iconBackground;
  final Color iconColor;
  final List<Widget> content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.paper,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: AppColors.ink.withValues(alpha: 0.30),
              blurRadius: 30,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: iconBackground,
                    shape: BoxShape.circle,
                  ),
                  child: ExcludeSemantics(
                    child: Icon(icon, size: 26, color: iconColor),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(title, style: AppText.pageTitle.copyWith(fontSize: 25)),
              for (final c in content) ...[const SizedBox(height: 16), c],
              const SizedBox(height: 16),
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                actions[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks a yes or no question in an [AppDialog]. True only for the confirm
/// button; Cancel, the barrier and the back button give false. The confirm is
/// a [DangerButton] when [danger], else a [PrimaryButton] (both 56 dp tall).
Future<bool> showConfirmDialog(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String body,
  required String confirmLabel,
  bool danger = false,
  Color iconBackground = AppColors.warnBg,
  Color iconColor = AppColors.warnInk,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: AppTheme.barrier,
    builder: (context) {
      final l10n = AppLocalizations.of(context);
      return AppDialog(
        icon: icon,
        title: title,
        iconBackground: iconBackground,
        iconColor: iconColor,
        content: [Text(body, style: AppText.body)],
        actions: [
          if (danger)
            DangerButton(
              label: confirmLabel,
              height: 56,
              onPressed: () => Navigator.of(context).pop(true),
            )
          else
            PrimaryButton(
              label: confirmLabel,
              height: 56,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(false),
              style: OutlinedButton.styleFrom(
                backgroundColor: AppColors.surface,
                foregroundColor: AppColors.ink,
                minimumSize: const Size(64, 56),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                side: const BorderSide(
                  color: AppColors.borderStrong,
                  width: 1.5,
                ),
                textStyle: AppText.button.copyWith(fontSize: 18),
              ),
              child: Text(l10n.cancel, textAlign: TextAlign.center),
            ),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

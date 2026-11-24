import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import 'plain_text_button.dart';

/// "Rotate": turns a page a quarter turn to the right each time it is tapped.
/// Used under the page picture in the document view and on Check corners.
/// The screen-reader label is the longer `rotateLabel`; [label] replaces the
/// visible text (the document view shows "Please wait…" while a turn runs),
/// and a null [onPressed] disables it.
class RotateButton extends StatelessWidget {
  const RotateButton({
    super.key,
    required this.onPressed,
    this.label,
    this.color = AppColors.green,
  });

  final VoidCallback? onPressed;
  final String? label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      label: label == null ? l10n.rotateLabel : '${l10n.rotateLabel}, $label',
      excludeSemantics: true,
      onTap: onPressed,
      child: PlainTextButton(
        label: label ?? l10n.rotate,
        onPressed: onPressed,
        icon: Icons.rotate_right_rounded,
        color: color,
        fontSize: 16,
      ),
    );
  }
}

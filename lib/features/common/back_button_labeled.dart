import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';

/// Arrow-back icon (20) plus a text label ("Back" by default), green bold 16,
/// at least 48 dp tall. Used in app bars instead of an icon-only button.
class BackButtonLabeled extends StatelessWidget {
  const BackButtonLabeled({super.key, required this.onPressed, this.label});

  final VoidCallback? onPressed;

  /// Null shows the translated "Back".
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: AppColors.green,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: AppText.button.copyWith(fontSize: 16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.arrow_back_rounded, size: 20),
            const SizedBox(width: 6),
            Flexible(child: Text(label ?? AppLocalizations.of(context).back)),
          ],
        ),
      ),
    );
  }
}

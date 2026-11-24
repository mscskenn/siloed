import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import 'button_content.dart';

/// Full-width main action: green fill, white 19 sp bold text, 58 dp tall,
/// radius 14. A null [onPressed] disables it.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = 58,
    this.fontSize,
    this.iconSize = 22,
  });

  final String label;
  final VoidCallback? onPressed;

  /// Decorative icon before the label. The label carries the meaning.
  final IconData? icon;

  /// 58 normally; 56 inside dialogs; 48 in compact rows.
  final double height;
  final double? fontSize;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          foregroundColor: AppColors.onGreen,
          disabledForegroundColor: AppColors.inkMuted,
          minimumSize: Size(64, height),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: fontSize == null
              ? AppText.button
              : AppText.button.copyWith(fontSize: fontSize),
        ).copyWith(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) return AppColors.border;
            if (states.contains(WidgetState.pressed)) {
              return AppColors.greenDark;
            }
            return AppColors.green;
          }),
        ),
        child: ButtonContent(label: label, icon: icon, iconSize: iconSize),
      ),
    );
  }
}

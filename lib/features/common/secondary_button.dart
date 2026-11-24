import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import 'button_content.dart';

/// Full-width outlined action: white fill, 1.5 dp green border, green bold
/// text, radius 12 to 14, 52 dp tall by default.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = 52,
    this.radius = 12,
    this.fontSize = 18,
    this.iconSize = 22,
  });

  final String label;
  final VoidCallback? onPressed;

  /// Decorative icon before the label.
  final IconData? icon;
  final double height;
  final double radius;
  final double fontSize;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.green,
          disabledForegroundColor: AppColors.inkMuted,
          minimumSize: Size(64, height),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
          side: BorderSide(
            color: onPressed == null ? AppColors.borderStrong : AppColors.green,
            width: 1.5,
          ),
          textStyle: AppText.button.copyWith(fontSize: fontSize),
        ),
        child: ButtonContent(label: label, icon: icon, iconSize: iconSize),
      ),
    );
  }
}

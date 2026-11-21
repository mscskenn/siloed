import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import 'button_content.dart';

/// No border, green bold text, at least 48 dp tall. Size 16 to 17 (17 by
/// default; 16 for small ones). On the dark camera screen pass
/// [AppColors.cameraLink] as [color].
class PlainTextButton extends StatelessWidget {
  const PlainTextButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color = AppColors.green,
    this.fontSize = 17,
  });

  final String label;
  final VoidCallback? onPressed;

  /// Decorative icon before the label.
  final IconData? icon;
  final Color color;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: color,
        disabledForegroundColor: AppColors.inkMuted,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: AppText.button.copyWith(fontSize: fontSize),
      ),
      child: ButtonContent(label: label, icon: icon, iconSize: 20),
    );
  }
}

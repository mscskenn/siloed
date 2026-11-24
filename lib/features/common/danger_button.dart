import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import 'button_content.dart';

/// Full-width outlined button for something that removes data: white fill,
/// 1.5 dp [AppColors.danger] border, danger text and icon (a trash can by
/// default), radius 14 (like PrimaryButton), 52 dp tall by default.
class DangerButton extends StatelessWidget {
  const DangerButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.delete_outline,
    this.height = 52,
  });

  final String label;
  final VoidCallback? onPressed;

  /// Decorative icon before the label. The label carries the meaning.
  final IconData icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.danger,
          disabledForegroundColor: AppColors.inkMuted,
          minimumSize: Size(64, height),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          side: BorderSide(
            color: onPressed == null
                ? AppColors.borderStrong
                : AppColors.danger,
            width: 1.5,
          ),
          textStyle: AppText.button.copyWith(fontSize: 17),
        ),
        child: ButtonContent(label: label, icon: icon, iconSize: 20),
      ),
    );
  }
}

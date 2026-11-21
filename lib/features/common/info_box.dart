import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// Soft box: [AppColors.panel] fill, radius 12, 14 dp padding, 16 sp text.
class InfoBox extends StatelessWidget {
  const InfoBox({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: DefaultTextStyle.merge(
          style: AppText.body.copyWith(fontSize: 16),
          child: child,
        ),
      ),
    );
  }
}

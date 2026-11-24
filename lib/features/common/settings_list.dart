import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// A white box with a 1.5 dp [AppColors.border] outline, radius 12, and a 1 dp
/// divider between its rows (handoff 4, "SettingsList"). The rows are the
/// caller's widgets; each should be at least 60 dp tall.
class SettingsList extends StatelessWidget {
  const SettingsList({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // A Container (not a DecoratedBox): the border takes its 1.5 dp of space,
    // so the rows never touch it.
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10.5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                const Divider(height: 1, thickness: 1, color: AppColors.border),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

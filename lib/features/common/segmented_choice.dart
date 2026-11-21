import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// Equal-width segments in one box (1.5 dp [AppColors.borderStrong] border,
/// clipped). Selected: green fill, white bold text. Unselected: white fill,
/// ink text. [options] keeps its order; the key is the value, the entry the
/// label.
class SegmentedChoice<T> extends StatelessWidget {
  const SegmentedChoice({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.height = 48,
    this.radius = 12,
    this.fontSize = 17,
  });

  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;

  /// 48 to 52 dp.
  final double height;

  /// 12 normally; 22 gives the fully round form of the setup screen.
  final double radius;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(radius),
      ),
      // Drawn on top, so the segments keep the full height (a 48 dp tap
      // target) and the border does not eat into it.
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: AppColors.borderStrong, width: 1.5),
        borderRadius: BorderRadius.circular(radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          for (final e in options.entries)
            Expanded(
              child: _Segment(
                label: e.value,
                selected: e.key == selected,
                fontSize: fontSize,
                onTap: () => onChanged(e.key),
              ),
            ),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.fontSize,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final double fontSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      excludeSemantics: true,
      label: label,
      onTap: onTap,
      child: Material(
        color: selected ? AppColors.green : AppColors.surface,
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: (selected ? AppText.bodyStrong : AppText.body).copyWith(
                  fontSize: fontSize,
                  color: selected ? AppColors.onGreen : AppColors.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

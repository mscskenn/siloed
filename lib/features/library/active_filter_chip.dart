import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';

/// One chosen filter in the library (handoff 4): green tint, no border, dark
/// green 16 sp text and an x on the right. Tapping it removes the filter; its
/// spoken label is "Remove [name]".
class ActiveFilterChip extends StatelessWidget {
  const ActiveFilterChip({
    super.key,
    required this.label,
    required this.onRemove,
  });

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: l10n.removeFilter(label),
      onTap: onRemove,
      child: Material(
        color: AppColors.greenTint,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onRemove,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.only(left: 14, right: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      style: AppText.body.copyWith(
                        fontSize: 16,
                        color: AppColors.greenDark,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: AppColors.greenDark,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

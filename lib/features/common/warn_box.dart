import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// Warning box: [AppColors.warnBg] fill, radius 12, 14 dp padding,
/// [AppColors.warnInk] text, optional warning icon before the text.
class WarnBox extends StatelessWidget {
  const WarnBox({super.key, required this.child, this.showIcon = false});

  final Widget child;
  final bool showIcon;

  @override
  Widget build(BuildContext context) {
    final content = DefaultTextStyle.merge(
      style: AppText.body.copyWith(fontSize: 16, color: AppColors.warnInk),
      child: child,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.warnBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: showIcon
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.warning_amber_rounded,
                      size: 22,
                      color: AppColors.warnInk,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: content),
                ],
              )
            : content,
      ),
    );
  }
}

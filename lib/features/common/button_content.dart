import 'package:material_ui/material_ui.dart';

/// Optional decorative icon (10 dp gap) and a label that wraps when long.
/// Shared by the button widgets in this folder.
class ButtonContent extends StatelessWidget {
  const ButtonContent({
    super.key,
    required this.label,
    this.icon,
    this.iconSize = 22,
  });

  final String label;
  final IconData? icon;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final text = Text(label, textAlign: TextAlign.center);
    if (icon == null) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: iconSize),
        const SizedBox(width: 10),
        Flexible(child: text),
      ],
    );
  }
}

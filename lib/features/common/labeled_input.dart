import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import 'activity_scope.dart';

/// Colour of the helper line under a [LabeledInput].
enum InputHelperStyle {
  /// Muted caption.
  normal,

  /// Bold green ("Both match").
  ok,

  /// Warning brown ("They don't match yet").
  warn,
}

/// A bold label above a 56 dp white box with a 1.5 dp border (green while
/// focused), radius 12, and an optional helper line below.
///
/// With [obscure] it is a password field: 20 sp text, a built-in Show / Hide
/// button on the right, and no autofill, suggestions or autocorrect.
class LabeledInput extends StatefulWidget {
  const LabeledInput({
    super.key,
    required this.label,
    required this.controller,
    this.showOptional = false,
    this.helper,
    this.helperStyle = InputHelperStyle.normal,
    this.obscure = false,
    this.showCheck = false,
    this.placeholder,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.focusNode,
    this.uppercase = false,
    this.plainText = false,
    this.incognito = false,
    this.keyboardType,
  });

  final String label;
  final TextEditingController controller;

  /// Adds the translated "(optional)" after the label, in regular weight.
  final bool showOptional;

  final String? helper;
  final InputHelperStyle helperStyle;

  /// Password field: hidden text with a Show / Hide toggle.
  final bool obscure;

  /// Green check icon inside the box on the right.
  final bool showCheck;

  final String? placeholder;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final FocusNode? focusNode;

  /// Capital letters on the keyboard (recovery key).
  final bool uppercase;

  /// Not a password, but autocorrect and suggestions are still off (codes
  /// such as the recovery key).
  final bool plainText;

  /// The text is about an encrypted document (a source, a total): the
  /// keyboard must not learn it into its own unencrypted dictionary.
  /// Suggestions and autocorrect stay on.
  final bool incognito;

  /// The keyboard to show (for example a number keyboard). Null: the normal one.
  final TextInputType? keyboardType;

  @override
  State<LabeledInput> createState() => _LabeledInputState();
}

class _LabeledInputState extends State<LabeledInput> {
  FocusNode? _ownNode;
  bool _focused = false;
  bool _revealed = false;

  FocusNode get _node => widget.focusNode ?? (_ownNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _node.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(LabeledInput old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      (old.focusNode ?? _ownNode)?.removeListener(_onFocus);
      _node.addListener(_onFocus);
    }
  }

  @override
  void dispose() {
    _node.removeListener(_onFocus);
    _ownNode?.dispose();
    super.dispose();
  }

  void _onFocus() {
    if (_node.hasFocus != _focused) setState(() => _focused = _node.hasFocus);
  }

  TextStyle _helperStyle() {
    switch (widget.helperStyle) {
      case InputHelperStyle.normal:
        return AppText.caption;
      case InputHelperStyle.ok:
        return AppText.caption.copyWith(
          color: AppColors.green,
          fontWeight: FontWeight.w700,
        );
      case InputHelperStyle.warn:
        return AppText.caption.copyWith(color: AppColors.warnInk);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hidden = widget.obscure && !_revealed;
    final textStyle = AppText.body.copyWith(
      fontSize: widget.obscure ? 20 : 18,
      height: 1.2,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            text: widget.label,
            style: AppText.bodyStrong,
            children: [
              if (widget.showOptional)
                TextSpan(
                  text: ' ${l10n.optional}',
                  style: AppText.body.copyWith(color: AppColors.inkMuted),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: () => _node.requestFocus(),
          child: Container(
            key: const ValueKey('labeled_input_box'),
            constraints: const BoxConstraints(minHeight: 56),
            padding: EdgeInsetsDirectional.only(
              start: 14,
              end: widget.obscure ? 6 : 14,
            ),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _focused ? AppColors.green : AppColors.borderStrong,
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: MergeSemantics(
                    child: Semantics(
                      label: widget.label,
                      child: TextField(
                        controller: widget.controller,
                        focusNode: _node,
                        keyboardType: widget.keyboardType,
                        obscureText: hidden,
                        enableSuggestions:
                            !(widget.obscure || widget.plainText),
                        autocorrect: !(widget.obscure || widget.plainText),
                        textCapitalization: widget.uppercase
                            ? TextCapitalization.characters
                            : TextCapitalization.none,
                        autofillHints: null,
                        enableIMEPersonalizedLearning: !(widget.obscure ||
                            widget.plainText ||
                            widget.incognito),
                        onChanged: (v) {
                          ActivityScope.report(context);
                          widget.onChanged?.call(v);
                        },
                        onSubmitted: widget.onSubmitted,
                        textInputAction: widget.textInputAction,
                        style: textStyle,
                        cursorColor: AppColors.green,
                        decoration: InputDecoration.collapsed(
                          hintText: widget.placeholder,
                          hintStyle: textStyle.copyWith(
                            color: AppColors.inkMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.showCheck)
                  const ExcludeSemantics(
                    child: Icon(
                      Icons.check_rounded,
                      size: 22,
                      color: AppColors.green,
                    ),
                  ),
                if (widget.obscure)
                  TextButton(
                    onPressed: () => setState(() => _revealed = !_revealed),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.green,
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      textStyle: AppText.button.copyWith(fontSize: 16),
                    ),
                    child: Text(_revealed ? l10n.hide : l10n.show),
                  ),
              ],
            ),
          ),
        ),
        if (widget.helper != null) ...[
          const SizedBox(height: 6),
          Text(widget.helper!, style: _helperStyle()),
        ],
      ],
    );
  }
}

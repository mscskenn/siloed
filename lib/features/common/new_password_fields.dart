import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'labeled_input.dart';

/// The two inputs used wherever a new master password is chosen (setup and
/// the screen after the recovery key): "Master password" with its helper, and
/// "Type it again" with the match message. The owner keeps the controllers
/// and decides what to do with [isValid].
class NewPasswordFields extends StatelessWidget {
  const NewPasswordFields({
    super.key,
    required this.password,
    required this.again,
    required this.onChanged,
  });

  final TextEditingController password;
  final TextEditingController again;

  /// Called after either input changes, so the owner can rebuild.
  final VoidCallback onChanged;

  /// Same rule as `KeyHierarchy.validateNewPassword`: at least this many
  /// characters, counted as runes (not UTF-16 units).
  static const int minLength = 8;

  /// True when the password is long enough and both inputs are equal.
  static bool isValid(String password, String again) =>
      password.runes.length >= minLength && password == again;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pw = password.text;
    final repeat = again.text;
    final tooShort = pw.isNotEmpty && pw.runes.length < minLength;
    final match = repeat.isNotEmpty && pw.isNotEmpty && repeat == pw;
    final mismatch = repeat.isNotEmpty && repeat != pw;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LabeledInput(
          label: l10n.masterPassword,
          controller: password,
          obscure: true,
          helper: l10n.passwordHelper,
          helperStyle:
              tooShort ? InputHelperStyle.warn : InputHelperStyle.normal,
          textInputAction: TextInputAction.next,
          onChanged: (_) => onChanged(),
        ),
        const SizedBox(height: 18),
        LabeledInput(
          label: l10n.typeAgain,
          controller: again,
          obscure: true,
          showCheck: match,
          helper: match
              ? l10n.bothMatch
              : (mismatch ? l10n.notMatching : null),
          helperStyle: match
              ? InputHelperStyle.ok
              : InputHelperStyle.warn,
          onChanged: (_) => onChanged(),
        ),
      ],
    );
  }
}

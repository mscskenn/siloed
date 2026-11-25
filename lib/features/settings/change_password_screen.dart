import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/back_button_labeled.dart';
import '../common/labeled_input.dart';
import '../common/new_password_fields.dart';
import '../common/primary_button.dart';
import '../common/warn_box.dart';
import '../unlock/session_controller.dart';

/// Settings -> Security -> Change master password (handoff 8.3).
/// Requires the current master password, then a validated new password
/// (minimum 8 chars, matching confirmation, not contained in the hint).
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();
  late final String? _hint = widget.session.hint;
  bool _busy = false;
  bool _wrongCurrent = false;
  bool _failed = false;

  bool get _hintHasPassword {
    final hint = _hint;
    return hint != null &&
        _next.text.isNotEmpty &&
        hint.toLowerCase().contains(_next.text.toLowerCase());
  }

  bool get _canSave =>
      !_busy &&
      _current.text.isNotEmpty &&
      NewPasswordFields.isValid(_next.text, _again.text) &&
      !_hintHasPassword;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_canSave) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _wrongCurrent = false;
      _failed = false;
    });
    try {
      await widget.session.changePassword(_current.text, _next.text);
      if (mounted) Navigator.of(context).pop(true);
    } on WrongSecret {
      if (mounted) setState(() => _wrongCurrent = true);
    } on SessionBusy {
      // Ignore double tap.
    } catch (e) {
      debugPrint('Change password failed (${e.runtimeType})');
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: BackButtonLabeled(
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).pop(false),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Semantics(
                      header: true,
                      child: Text(l10n.changePassword, style: AppText.display),
                    ),
                    const SizedBox(height: 18),
                    LabeledInput(
                      label: l10n.currentPassword,
                      controller: _current,
                      obscure: true,
                      helper: _wrongCurrent ? l10n.wrongPassword : null,
                      helperStyle: InputHelperStyle.warn,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) => setState(() {
                        if (_wrongCurrent) _wrongCurrent = false;
                      }),
                    ),
                    const SizedBox(height: 18),
                    NewPasswordFields(
                      password: _next,
                      again: _again,
                      onChanged: () => setState(() {}),
                    ),
                    if (_hintHasPassword) ...[
                      const SizedBox(height: 16),
                      WarnBox(
                        showIcon: true,
                        child: Text(l10n.hintHasPassword),
                      ),
                    ],
                    if (_failed) ...[
                      const SizedBox(height: 16),
                      WarnBox(showIcon: true, child: Text(l10n.somethingWrong)),
                    ],
                    const SizedBox(height: 18),
                    const Spacer(),
                    PrimaryButton(
                      label: _busy ? l10n.pleaseWait : l10n.saveNewPassword,
                      onPressed: _canSave ? _save : null,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

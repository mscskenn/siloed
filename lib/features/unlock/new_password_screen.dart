import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/back_button_labeled.dart';
import '../common/new_password_fields.dart';
import '../common/primary_button.dart';
import 'session_controller.dart';

/// Chooses a new master password after the recovery key (or fingerprint) was
/// used. The user is already unlocked here. Back keeps the old password.
class NewPasswordScreen extends StatefulWidget {
  const NewPasswordScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends State<NewPasswordScreen> {
  final _password = TextEditingController();
  final _again = TextEditingController();
  bool _busy = false;
  bool _hintProblem = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSession);
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSession);
    _password.dispose();
    _again.dispose();
    super.dispose();
  }

  // Locked while this screen is open (auto-lock): leave, so nothing but the
  // lock screen is left on top.
  void _onSession() {
    if (!widget.session.isUnlocked && mounted) _leave();
  }

  void _leave() => Navigator.of(context).popUntil((r) => r.isFirst);

  Future<void> _save() async {
    if (_busy || !NewPasswordFields.isValid(_password.text, _again.text)) {
      return;
    }
    setState(() {
      _busy = true;
      _hintProblem = false;
      _failed = false;
    });
    var saved = false;
    try {
      await widget.session.resetPasswordUnlocked(_password.text);
      saved = true;
    } on SessionBusy {
      // Already working; nothing to say.
    } on ArgumentError {
      // Only the hint check can fail here (the length was checked above).
      if (mounted) setState(() => _hintProblem = true);
    } catch (e) {
      debugPrint('Saving the new password failed (${e.runtimeType})');
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (saved && mounted) _leave();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ok = NewPasswordFields.isValid(_password.text, _again.text);
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BackButtonLabeled(onPressed: _busy ? null : _leave),
              const SizedBox(height: 18),
              Text(l10n.newPasswordTitle, style: AppText.display),
              const SizedBox(height: 18),
              NewPasswordFields(
                password: _password,
                again: _again,
                onChanged: () => setState(() {}),
              ),
              if (_hintProblem || _failed) ...[
                const SizedBox(height: 18),
                Text(
                  _hintProblem ? l10n.hintHasPassword : l10n.somethingWrong,
                  style: AppText.caption.copyWith(color: AppColors.warnInk),
                ),
              ],
              const SizedBox(height: 18),
              PrimaryButton(
                label: _busy ? l10n.pleaseWait : l10n.saveNewPassword,
                onPressed: (ok && !_busy) ? _save : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

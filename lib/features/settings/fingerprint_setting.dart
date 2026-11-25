import 'package:material_ui/material_ui.dart';

import '../../core/security/biometric_unlock.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/app_dialog.dart';
import '../common/labeled_input.dart';
import '../common/primary_button.dart';
import '../common/secondary_button.dart';
import '../unlock/session_controller.dart';

/// The "Unlock with fingerprint" row with a switch (handoff 9, Settings,
/// Security). Self-contained: it needs only the session, so Task 21 can put
/// it into the Security list unchanged.
///
/// Hidden when the phone cannot do fingerprint unlock and it is off. Turning
/// it on asks for the master password first; turning it off is immediate.
class FingerprintSetting extends StatefulWidget {
  const FingerprintSetting({
    super.key,
    required this.session,
    this.available,
  });

  final SessionController session;

  /// Optional pre-resolved availability (avoids a second async frame when
  /// [SettingsScreen] has already checked `session.fingerprintAvailable()`).
  final bool? available;

  @override
  State<FingerprintSetting> createState() => _FingerprintSettingState();
}

class _FingerprintSettingState extends State<FingerprintSetting> {
  late final Future<bool> _available = widget.available != null
      ? Future<bool>.value(widget.available!)
      : widget.session.fingerprintAvailable();
  bool _busy = false;

  Future<void> _toggle(bool on) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (on) {
        await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => _ConfirmPasswordDialog(session: widget.session),
        );
      } else {
        await widget.session.disableFingerprint();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (widget.available != null) {
      return _buildBody(context, l10n, widget.available!);
    }
    return FutureBuilder<bool>(
      future: _available,
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        return _buildBody(context, l10n, snapshot.data!);
      },
    );
  }

  Widget _buildBody(BuildContext context, AppLocalizations l10n, bool avail) {
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final on = widget.session.fingerprintEnabled;
        if (!avail && !on) return const SizedBox.shrink();
        return MergeSemantics(
          child: Semantics(
            toggled: on,
            child: InkWell(
              onTap: _busy ? null : () => _toggle(!on),
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 60),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.fingerprintUnlock,
                          style: AppText.bodyStrong,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Transform.scale(
                        scale: 1.15,
                        child: Switch(
                          value: on,
                          onChanged: _busy ? null : _toggle,
                          activeThumbColor: AppColors.onGreen,
                          activeTrackColor: AppColors.green,
                          inactiveThumbColor: AppColors.surface,
                          inactiveTrackColor: AppColors.borderStrong,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Asks for the master password, then turns fingerprint unlock on (the
/// system prompt appears from inside that call). Pops true when it is on.
class _ConfirmPasswordDialog extends StatefulWidget {
  const _ConfirmPasswordDialog({required this.session});

  final SessionController session;

  @override
  State<_ConfirmPasswordDialog> createState() => _ConfirmPasswordDialogState();
}

enum _Problem { wrongPassword, notSetUp, failed }

class _ConfirmPasswordDialogState extends State<_ConfirmPasswordDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  _Problem? _problem;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _turnOn() async {
    if (_busy || _password.text.isEmpty) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    var done = false;
    try {
      await widget.session.enableFingerprint(_password.text);
      done = true;
    } on WrongSecret {
      _problem = _Problem.wrongPassword;
    } on FingerprintNotSetUp {
      _problem = _Problem.notSetUp;
    } on FingerprintCancelled {
      // The person closed the system prompt: back to the settings, still off.
      if (mounted) Navigator.of(context).pop(false);
      return;
    } on SessionBusy {
      // Already working; nothing to say.
    } on StateError {
      // The app was locked meanwhile; the lock screen takes over.
      if (mounted) Navigator.of(context).pop(false);
      return;
    } catch (e) {
      debugPrint('Turning on fingerprint unlock failed (${e.runtimeType})');
      _problem = _Problem.failed;
    }
    if (!mounted) return;
    if (done) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final message = switch (_problem) {
      _Problem.wrongPassword => l10n.wrongPassword,
      _Problem.notSetUp => l10n.fingerprintNotSetUp,
      _Problem.failed => l10n.somethingWrong,
      null => null,
    };
    return PopScope(
      canPop: !_busy,
      child: AppDialog(
        icon: Icons.fingerprint_rounded,
        iconBackground: AppColors.greenTint,
        iconColor: AppColors.greenDark,
        title: l10n.fingerprintConfirmTitle,
        content: [
          LabeledInput(
            label: l10n.masterPassword,
            controller: _password,
            obscure: true,
            helper: message,
            helperStyle: InputHelperStyle.warn,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _turnOn(),
          ),
        ],
        actions: [
          PrimaryButton(
            label: _busy ? l10n.pleaseWait : l10n.turnOn,
            height: 56,
            onPressed: (_busy || _password.text.isEmpty) ? null : _turnOn,
          ),
          SecondaryButton(
            label: l10n.cancel,
            height: 56,
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }
}

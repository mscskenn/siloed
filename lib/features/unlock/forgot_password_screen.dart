import 'package:material_ui/material_ui.dart';

import '../../core/security/app_lock_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/back_button_labeled.dart';
import '../common/info_box.dart';
import '../common/labeled_input.dart';
import '../common/primary_button.dart';
import '../common/secondary_button.dart';
import 'new_password_screen.dart';
import 'session_controller.dart';
import 'throttle_countdown.dart';

/// Opens the documents with the recovery key (or the fingerprint when
/// [fingerprintUnlock] is given) and then asks for a new master password.
/// Not in the approved design: built from the handoff's patterns (8.3).
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({
    super.key,
    required this.session,
    required this.lock,
    this.fingerprintUnlock,
  });

  final SessionController session;
  final AppLockController lock;

  /// Runs the fingerprint unlock on the session
  /// ([SessionController.unlockWithFingerprint]). Null hides the button.
  final Future<void> Function()? fingerprintUnlock;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _key = TextEditingController();
  late final ThrottleCountdown _countdown;
  bool _busy = false;
  bool _wrong = false;
  bool _malformed = false;
  bool _failed = false;
  // Fingerprint unlock turned itself off during an attempt here.
  bool _fingerprintOff = false;

  @override
  void initState() {
    super.initState();
    _countdown = ThrottleCountdown(widget.lock);
  }

  @override
  void dispose() {
    _countdown.dispose();
    _key.dispose();
    super.dispose();
  }

  void _clearErrors() {
    _wrong = false;
    _malformed = false;
    _failed = false;
  }

  /// Runs one unlock attempt. After it, the session decides: if it is
  /// unlocked, move on to the new-password screen.
  Future<void> _attempt(Future<void> Function() unlock) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _clearErrors();
    });
    try {
      await unlock();
    } on WrongSecret {
      if (mounted) setState(() => _wrong = true);
    } on MalformedRecoveryKey {
      if (mounted) setState(() => _malformed = true);
    } on TooManyAttempts {
      // The countdown shows the wait.
    } on SessionBusy {
      // Already working; nothing to say.
    } catch (e) {
      debugPrint('Recovery unlock failed (${e.runtimeType})');
      if (mounted) setState(() => _failed = true);
    } finally {
      _countdown.refresh();
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted || !widget.session.isUnlocked) return;
    _key.clear();
    // The router already shows the documents underneath; this screen is
    // replaced by the new-password screen.
    await Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute<void>(
        builder: (_) => NewPasswordScreen(session: widget.session),
      ),
    );
  }

  Future<void> _useKey() =>
      _attempt(() => widget.session.unlockWithRecoveryKey(_key.text));

  Future<void> _useFingerprint() => _attempt(() async {
    await widget.fingerprintUnlock!();
    if (widget.session.fingerprintWasTurnedOff && mounted) {
      setState(() => _fingerprintOff = true);
    }
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // No system back while an attempt runs: the new-password screen must not
    // be skipped after the vault was already opened.
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            child: ListenableBuilder(
              listenable: _countdown,
              builder: (context, _) {
                final waiting = _countdown.waiting;
                String? error;
                if (waiting) {
                  error = l10n.tooManyTries(_countdown.seconds);
                } else if (_malformed) {
                  error = l10n.malformedRecoveryKey;
                } else if (_wrong) {
                  error = l10n.wrongRecoveryKey;
                } else if (_failed) {
                  error = l10n.somethingWrong;
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    BackButtonLabeled(
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(height: 18),
                    Text(l10n.forgotTitle, style: AppText.display),
                    const SizedBox(height: 8),
                    Text(
                      l10n.forgotBody,
                      style: AppText.body.copyWith(color: AppColors.inkMuted),
                    ),
                    if (_fingerprintOff) ...[
                      const SizedBox(height: 18),
                      InfoBox(child: Text(l10n.fingerprintChanged)),
                    ] else if (widget.fingerprintUnlock != null) ...[
                      const SizedBox(height: 18),
                      SecondaryButton(
                        label: l10n.useFingerprint,
                        icon: Icons.fingerprint_rounded,
                        onPressed: (_busy || waiting) ? null : _useFingerprint,
                      ),
                    ],
                    const SizedBox(height: 18),
                    LabeledInput(
                      label: l10n.recoveryKeyLabel,
                      controller: _key,
                      plainText: true,
                      uppercase: true,
                      helper: error ?? l10n.recoveryKeyHelper,
                      helperStyle: error == null
                          ? InputHelperStyle.normal
                          : InputHelperStyle.warn,
                      textInputAction: TextInputAction.done,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _useKey(),
                    ),
                    const SizedBox(height: 18),
                    PrimaryButton(
                      label: _busy ? l10n.pleaseWait : l10n.openWithKey,
                      onPressed: (_busy || waiting || _key.text.trim().isEmpty)
                          ? null
                          : _useKey,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

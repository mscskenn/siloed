import 'dart:async';

import 'package:material_ui/material_ui.dart' hide LockState;

import '../../core/security/app_lock_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/info_box.dart';
import '../common/labeled_input.dart';
import '../common/plain_text_button.dart';
import '../common/primary_button.dart';
import 'fingerprint_section.dart';
import 'forgot_password_screen.dart';
import 'session_controller.dart';
import 'throttle_countdown.dart';

/// The lock screen (handoff 6.3). Shown whenever a vault exists and the app
/// is locked.
class UnlockScreen extends StatefulWidget {
  const UnlockScreen({
    super.key,
    required this.session,
    required this.lock,
    this.hasPendingShare = false,
  });

  final SessionController session;
  final AppLockController lock;
  final bool hasPendingShare;

  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<UnlockScreen> {
  final _password = TextEditingController();
  late final ThrottleCountdown _countdown;
  late final String? _hint;
  bool _busy = false;

  // The fingerprint prompt is open (the button and Unlock are off meanwhile).
  bool _fingerprintBusy = false;

  // Fingerprint unlock is on and this phone can do it (checked once).
  bool _fingerprintAvailable = false;
  bool _autoStarted = false;
  bool _wrong = false;
  bool _failed = false;
  bool _showHint = false;

  @override
  void initState() {
    super.initState();
    _countdown = ThrottleCountdown(widget.lock);
    _hint = widget.session.hint;
    widget.session.addListener(_onSession);
    unawaited(_checkFingerprint());
  }

  void _onSession() {
    if (mounted) setState(() {});
  }

  bool get _showFingerprint =>
      _fingerprintAvailable && widget.session.fingerprintEnabled;

  Future<void> _checkFingerprint() async {
    if (!widget.session.fingerprintEnabled) return;
    final ok = await widget.session.fingerprintAvailable();
    if (!mounted || !ok) return;
    setState(() => _fingerprintAvailable = true);
    // Once, after the first frame that shows the button; never again by
    // itself on this screen (not after a cancel, not after a rebuild).
    if (_autoStarted) return;
    _autoStarted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_useFingerprint());
    });
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSession);
    _countdown.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    if (_busy ||
        _fingerprintBusy ||
        _countdown.waiting ||
        _password.text.isEmpty) {
      return;
    }
    setState(() {
      _busy = true;
      _wrong = false;
      _failed = false;
    });
    try {
      await widget.session.unlock(_password.text);
      // Where to go is decided by the router from the session state.
    } on WrongSecret {
      if (mounted) setState(() => _wrong = true);
    } on TooManyAttempts {
      // The countdown below shows the wait.
    } on SessionBusy {
      // Already working; nothing to say.
    } catch (e) {
      debugPrint('Unlock failed (${e.runtimeType})');
      if (mounted) setState(() => _failed = true);
    } finally {
      _countdown.refresh();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useFingerprint() async {
    if (_busy || _fingerprintBusy || !_showFingerprint) return;
    setState(() {
      _fingerprintBusy = true;
      _wrong = false;
      _failed = false;
    });
    try {
      await widget.session.unlockWithFingerprint();
      // Unlocked: the router shows the documents. Cancelled: stay here.
    } on SessionBusy {
      // Already working; nothing to say.
    } catch (e) {
      debugPrint('Fingerprint unlock failed (${e.runtimeType})');
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _fingerprintBusy = false);
    }
  }

  void _openForgot() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ForgotPasswordScreen(
          session: widget.session,
          lock: widget.lock,
          fingerprintUnlock: _showFingerprint
              ? widget.session.unlockWithFingerprint
              : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hint = _hint;

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 56, 24, 28),
                child: ListenableBuilder(
                  listenable: _countdown,
                  builder: (context, _) {
                    final waiting = _countdown.waiting;
                    String? error;
                    if (waiting) {
                      error = l10n.tooManyTries(_countdown.seconds);
                    } else if (_wrong) {
                      error = l10n.wrongPassword;
                    } else if (_failed) {
                      error = l10n.somethingWrong;
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _Header(),
                        if (widget.lock.lockedByInactivity) ...[
                          const SizedBox(height: 16),
                          InfoBox(child: Text(l10n.lockedAutoIdle)),
                        ],
                        if (widget.session.fingerprintWasTurnedOff) ...[
                          const SizedBox(height: 20),
                          InfoBox(child: Text(l10n.fingerprintChanged)),
                        ],
                        if (widget.hasPendingShare) ...[
                          const SizedBox(height: 16),
                          InfoBox(child: Text(l10n.sharedPdfWaiting)),
                        ],
                        if (_showFingerprint) ...[
                          const SizedBox(height: 20),
                          FingerprintSection(
                            onPressed: (_busy || _fingerprintBusy)
                                ? null
                                : _useFingerprint,
                          ),
                        ],
                        const SizedBox(height: 20),
                        LabeledInput(
                          label: l10n.masterPassword,
                          controller: _password,
                          obscure: true,
                          helper: error,
                          helperStyle: InputHelperStyle.warn,
                          textInputAction: TextInputAction.done,
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (_) => _unlock(),
                        ),
                        const SizedBox(height: 20),
                        PrimaryButton(
                          label: _busy ? l10n.pleaseWait : l10n.unlock,
                          onPressed:
                              (_busy ||
                                  _fingerprintBusy ||
                                  waiting ||
                                  _password.text.isEmpty)
                              ? null
                              : _unlock,
                        ),
                        const SizedBox(height: 20),
                        const Spacer(),
                        PlainTextButton(
                          label: l10n.showHint,
                          onPressed: () =>
                              setState(() => _showHint = !_showHint),
                        ),
                        if (_showHint) ...[
                          const SizedBox(height: 4),
                          InfoBox(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(hint ?? l10n.noHint),
                                if (hint != null) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    l10n.hintWarningLock,
                                    style: AppText.caption.copyWith(
                                      color: AppColors.warnInk,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                        ],
                        PlainTextButton(
                          label: l10n.forgotPassword,
                          onPressed: _openForgot,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: const BoxDecoration(
            color: AppColors.greenTint,
            shape: BoxShape.circle,
          ),
          child: const ExcludeSemantics(
            child: Icon(
              Icons.lock_outline_rounded,
              size: 34,
              color: AppColors.greenDark,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          l10n.appName,
          style: AppText.display,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        Text(
          l10n.lockedLine,
          style: AppText.body.copyWith(color: AppColors.inkMuted),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

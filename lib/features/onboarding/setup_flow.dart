import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../backup/backup_ports.dart';
import '../backup/restore_screen.dart';
import '../common/labeled_input.dart';
import '../common/new_password_fields.dart';
import '../common/plain_text_button.dart';
import '../common/primary_button.dart';
import '../common/segmented_choice.dart';
import '../common/warn_box.dart';
import '../unlock/session_controller.dart';
import 'recovery_key_screen.dart';

/// First-run setup (handoff 6.1): language, master password, hint. Continue
/// creates the vault; the recovery key screen (step 2) is pushed from inside
/// that call and decides whether anything is saved. Also offers "Restore from
/// a backup" for reinstall or new-phone recovery.
class SetupFlow extends StatefulWidget {
  const SetupFlow({
    super.key,
    required this.session,
    this.backupPort = const PluginBackupFilePort(),
    this.onFinished,
  });

  final SessionController session;
  final BackupFilePort backupPort;

  /// Called after the vault was created and the user finished step 2, so the
  /// app can re-read the session state.
  final VoidCallback? onFinished;

  @override
  State<SetupFlow> createState() => _SetupFlowState();
}

class _SetupFlowState extends State<SetupFlow> {
  final _password = TextEditingController();
  final _again = TextEditingController();
  final _hint = TextEditingController();
  bool _busy = false;
  bool _failed = false;

  @override
  void dispose() {
    _password.dispose();
    _again.dispose();
    _hint.dispose();
    super.dispose();
  }

  bool get _hintHasPassword =>
      _password.text.isNotEmpty &&
      _hint.text.toLowerCase().contains(_password.text.toLowerCase());

  bool get _canContinue =>
      NewPasswordFields.isValid(_password.text, _again.text) &&
      !_hintHasPassword;

  Future<void> _setLanguage(String code) async {
    try {
      await widget.session.setLanguage(code);
    } catch (e) {
      debugPrint('Could not save the language (${e.runtimeType})');
    }
  }

  /// Pushes step 2 and completes with its result. Always completes (see
  /// [RecoveryKeyScreen]).
  Future<bool> _confirmKey(String recoveryKey) {
    final result = Completer<bool>();
    if (!mounted) return Future.value(false);
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RecoveryKeyScreen(
          recoveryKey: recoveryKey,
          onResult: (v) {
            if (!result.isCompleted) result.complete(v);
          },
        ),
      ),
    );
    return result.future;
  }

  Future<void> _continue() async {
    if (_busy || !_canContinue) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await widget.session.createVault(
        _password.text,
        hint: _hint.text.isEmpty ? null : _hint.text,
        confirmRecoveryKey: _confirmKey,
      );
      if (mounted && widget.session.hasVault) widget.onFinished?.call();
    } on SessionBusy {
      // Already working; nothing to say.
    } catch (e) {
      debugPrint('Setup failed (${e.runtimeType})');
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode == 'tl'
        ? 'tl'
        : 'en';

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(l10n.setupStep1, style: AppText.caption),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 190,
                          child: SegmentedChoice<String>(
                            options: {
                              'en': l10n.langEnglish,
                              'tl': l10n.langTagalog,
                            },
                            selected: lang,
                            onChanged: _setLanguage,
                            height: 48,
                            radius: 24,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(l10n.setupTitle, style: AppText.display),
                    const SizedBox(height: 8),
                    Text(
                      l10n.setupIntro,
                      style: AppText.body.copyWith(color: AppColors.inkMuted),
                    ),
                    const SizedBox(height: 18),
                    NewPasswordFields(
                      password: _password,
                      again: _again,
                      onChanged: () => setState(() {}),
                    ),
                    const SizedBox(height: 18),
                    LabeledInput(
                      label: l10n.hintLabel,
                      showOptional: true,
                      controller: _hint,
                      placeholder: l10n.hintPlaceholder,
                      helper: l10n.hintHelper,
                      textInputAction: TextInputAction.done,
                      onChanged: (_) => setState(() {}),
                    ),
                    if (_hintHasPassword) ...[
                      const SizedBox(height: 18),
                      WarnBox(
                        showIcon: true,
                        child: Text(l10n.hintHasPassword),
                      ),
                    ],
                    if (_failed) ...[
                      const SizedBox(height: 18),
                      Text(
                        l10n.somethingWrong,
                        style: AppText.caption.copyWith(
                          color: AppColors.warnInk,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    const Spacer(),
                    PrimaryButton(
                      label: _busy ? l10n.pleaseWait : l10n.continueBtn,
                      onPressed: (_canContinue && !_busy) ? _continue : null,
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: PlainTextButton(
                        label: l10n.restoreBackup,
                        onPressed: _busy
                            ? null
                            : () {
                                Navigator.of(context).push<void>(
                                  MaterialPageRoute<void>(
                                    builder: (_) => RestoreScreen(
                                      session: widget.session,
                                      backupPort: widget.backupPort,
                                      replacingExisting: false,
                                      onRestored: widget.onFinished,
                                    ),
                                  ),
                                );
                              },
                      ),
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

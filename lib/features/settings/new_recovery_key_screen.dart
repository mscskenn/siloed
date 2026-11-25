import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/back_button_labeled.dart';
import '../common/labeled_input.dart';
import '../common/primary_button.dart';
import '../common/warn_box.dart';
import '../export/export_ports.dart';
import '../onboarding/recovery_key_screen.dart';
import '../unlock/session_controller.dart';

/// Settings -> Security -> Print a new recovery key.
/// Verifies the current master password, then shows [RecoveryKeyScreen] (with
/// Print key, checkbox, and last-6 type-back). Only overwrites the stored key
/// when the user finishes confirmation.
class NewRecoveryKeyScreen extends StatefulWidget {
  const NewRecoveryKeyScreen({
    super.key,
    required this.session,
    this.printer = const PluginPrintPort(),
  });

  final SessionController session;
  final PrintPort printer;

  @override
  State<NewRecoveryKeyScreen> createState() => _NewRecoveryKeyScreenState();
}

class _NewRecoveryKeyScreenState extends State<NewRecoveryKeyScreen> {
  final _password = TextEditingController();
  bool _busy = false;
  bool _wrong = false;
  bool _failed = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<bool> _confirmKey(String recoveryKey) {
    final result = Completer<bool>();
    if (!mounted) return Future.value(false);
    final l10n = AppLocalizations.of(context);
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RecoveryKeyScreen(
          recoveryKey: recoveryKey,
          printer: widget.printer,
          nowMs: widget.session.nowMs,
          backLabel: l10n.back,
          finishLabel: l10n.importDone,
          onResult: (v) {
            if (!result.isCompleted) result.complete(v);
          },
        ),
      ),
    );
    return result.future;
  }

  Future<void> _continue() async {
    if (_busy || _password.text.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _wrong = false;
      _failed = false;
    });
    try {
      final updated = await widget.session.rotateRecoveryKeyWithConfirm(
        _password.text,
        confirmRecoveryKey: _confirmKey,
      );
      if (mounted && updated) {
        Navigator.of(context).pop(true);
      }
    } on WrongSecret {
      if (mounted) setState(() => _wrong = true);
    } on SessionBusy {
      // Already running.
    } catch (e) {
      debugPrint('Rotate recovery key failed (${e.runtimeType})');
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
                      child: Text(l10n.printNewKey, style: AppText.display),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.newKeyIntro,
                      style: AppText.body.copyWith(color: AppColors.inkMuted),
                    ),
                    const SizedBox(height: 18),
                    LabeledInput(
                      label: l10n.masterPassword,
                      controller: _password,
                      obscure: true,
                      helper: _wrong ? l10n.wrongPassword : null,
                      helperStyle: InputHelperStyle.warn,
                      textInputAction: TextInputAction.done,
                      onChanged: (_) => setState(() {
                        if (_wrong) _wrong = false;
                      }),
                      onSubmitted: (_) => unawaited(_continue()),
                    ),
                    if (_failed) ...[
                      const SizedBox(height: 16),
                      WarnBox(showIcon: true, child: Text(l10n.somethingWrong)),
                    ],
                    const SizedBox(height: 18),
                    const Spacer(),
                    PrimaryButton(
                      label: _busy ? l10n.pleaseWait : l10n.continueBtn,
                      onPressed: (_busy || _password.text.isEmpty)
                          ? null
                          : _continue,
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

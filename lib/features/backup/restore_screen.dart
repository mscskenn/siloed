import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/crypto/aead.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/app_dialog.dart';
import '../common/back_button_labeled.dart';
import '../common/info_box.dart';
import '../common/labeled_input.dart';
import '../common/plain_text_button.dart';
import '../common/primary_button.dart';
import '../common/secondary_button.dart';
import '../common/warn_box.dart';
import '../unlock/session_controller.dart';
import 'backup_ports.dart';
import 'backup_service.dart';

enum _RestoreError { none, wrongSecret, corrupt, failed }

/// Screen for restoring an encrypted `.siloed` backup file.
///
/// Used both during first-run Setup (`replacingExisting: false`) and from
/// Settings (`replacingExisting: true`, where restoring replaces the existing
/// vault after a confirmation warning).
class RestoreScreen extends StatefulWidget {
  const RestoreScreen({
    super.key,
    required this.session,
    required this.replacingExisting,
    this.backupPort = const PluginBackupFilePort(),
    this.onRestored,
  });

  final SessionController session;
  final bool replacingExisting;
  final BackupFilePort backupPort;
  final VoidCallback? onRestored;

  @override
  State<RestoreScreen> createState() => _RestoreScreenState();
}

class _RestoreScreenState extends State<RestoreScreen> {
  final _secret = TextEditingController();
  final _secretFocus = FocusNode();
  PickedBackupFile? _picked;
  bool _busy = false;
  double? _progress;
  _RestoreError _error = _RestoreError.none;

  bool get _canRestore =>
      !_busy && _picked != null && _secret.text.trim().isNotEmpty;

  @override
  void dispose() {
    _secret.dispose();
    _secretFocus.dispose();
    final p = _picked;
    _picked = null;
    if (p != null) unawaited(p.cleanup());
    super.dispose();
  }

  Future<void> _pickFile() async {
    if (_busy) return;
    _secretFocus.unfocus();
    try {
      final picked = await widget.backupPort.pickBackupFile(
        runExternal: widget.session.duringExternalActivity,
      );
      if (picked == null) return;
      if (!mounted) {
        await picked.cleanup();
        return;
      }
      final prev = _picked;
      setState(() {
        _picked = picked;
        _error = _RestoreError.none;
      });
      if (prev != null) unawaited(prev.cleanup());
    } catch (e) {
      debugPrint('Could not pick backup file (${e.runtimeType})');
      if (mounted) setState(() => _error = _RestoreError.failed);
    }
  }

  Future<void> _restore() async {
    if (!_canRestore) return;
    _secretFocus.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = _picked!;
    final l10n = AppLocalizations.of(context);

    if (widget.replacingExisting) {
      final confirmed = await showConfirmDialog(
        context,
        icon: Icons.warning_amber_rounded,
        title: l10n.restoreReplaceTitle,
        body: l10n.restoreReplaceBody,
        confirmLabel: l10n.restoreReplaceConfirm,
        danger: true,
      );
      if (!confirmed || !mounted) return;
      // Ensure closing the dialog never restores focus / reopens the keyboard.
      _secretFocus.unfocus();
      FocusManager.instance.primaryFocus?.unfocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _secretFocus.unfocus();
          FocusManager.instance.primaryFocus?.unfocus();
        }
      });
    }

    setState(() {
      _busy = true;
      _progress = 0.0;
      _error = _RestoreError.none;
    });

    try {
      await widget.session.restoreFromBackup(
        File(picked.path),
        _secret.text,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      final donePicked = _picked;
      _picked = null;
      if (donePicked != null) await donePicked.cleanup();
      if (!mounted) return;
      widget.onRestored?.call();
      Navigator.of(context).popUntil((r) => r.isFirst);
    } on AuthFailure {
      if (mounted) setState(() => _error = _RestoreError.wrongSecret);
    } on BackupCorruptException {
      if (mounted) setState(() => _error = _RestoreError.corrupt);
    } on FormatException {
      if (mounted) setState(() => _error = _RestoreError.corrupt);
    } on SessionBusy {
      // Already busy; ignore.
    } catch (e) {
      debugPrint('Restore failed (${e.runtimeType})');
      if (mounted) setState(() => _error = _RestoreError.failed);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final errorMessage = switch (_error) {
      _RestoreError.none => null,
      _RestoreError.wrongSecret => l10n.restoreWrongSecret,
      _RestoreError.corrupt => l10n.restoreCorrupt,
      _RestoreError.failed => l10n.somethingWrong,
    };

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
                            : () => Navigator.of(context).pop(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Semantics(
                      header: true,
                      child: Text(l10n.restoreTitle, style: AppText.display),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.restoreIntro,
                      style: AppText.body.copyWith(color: AppColors.inkMuted),
                    ),
                    if (widget.replacingExisting) ...[
                      const SizedBox(height: 16),
                      WarnBox(
                        showIcon: true,
                        child: Text(l10n.restoreReplaceBody),
                      ),
                    ],
                    const SizedBox(height: 18),
                    if (_picked == null)
                      SecondaryButton(
                        label: l10n.restorePickFile,
                        icon: Icons.folder_open_rounded,
                        height: 54,
                        onPressed: _busy ? null : _pickFile,
                      )
                    else
                      InfoBox(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              l10n.restorePickedFile(_picked!.name),
                              style: AppText.bodyStrong.copyWith(fontSize: 16),
                            ),
                            const SizedBox(height: 4),
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: PlainTextButton(
                                label: l10n.restoreChangeFile,
                                onPressed: _busy ? null : _pickFile,
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 18),
                    LabeledInput(
                      label: l10n.restoreSecretLabel,
                      controller: _secret,
                      focusNode: _secretFocus,
                      obscure: true,
                      helper: l10n.restoreSecretHelper,
                      textInputAction: TextInputAction.done,
                      onChanged: (_) => setState(() {
                        if (_error != _RestoreError.none) {
                          _error = _RestoreError.none;
                        }
                      }),
                      onSubmitted: (_) {
                        if (_canRestore) unawaited(_restore());
                      },
                    ),
                    if (errorMessage != null) ...[
                      const SizedBox(height: 16),
                      WarnBox(showIcon: true, child: Text(errorMessage)),
                    ],
                    if (_busy) ...[
                      const SizedBox(height: 16),
                      LinearProgressIndicator(
                        value: _progress,
                        color: AppColors.green,
                        backgroundColor: AppColors.panel,
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.restoreWorking,
                        style: AppText.caption.copyWith(color: AppColors.ink),
                      ),
                    ],
                    const SizedBox(height: 18),
                    const Spacer(),
                    PrimaryButton(
                      label: _busy ? l10n.pleaseWait : l10n.restoreAction,
                      onPressed: _canRestore ? _restore : null,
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

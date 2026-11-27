import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/vault/vault.dart' show FileTooLarge;
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/primary_button.dart';
import '../common/warn_box.dart';
import '../details/details_change.dart';
import '../details/details_screen.dart';
import '../export/share_copy_dialog.dart' show DialogCancelButton;
import '../unlock/session_controller.dart';
import '../unlock/unlocked_services.dart';
import 'import_service.dart'
    show ImportClosedException, PickedFile, importLimitBytes;
import 'incoming_metadata.dart';
import 'incoming_share_port.dart';
import 'mime_sniffer.dart' show mimePdf, sniffMime;

enum _Phase { confirming, importing, done, failed }

enum _ShareFailure { tooLarge, unreadable, onlyPdf, locked, saveFailed }

/// Validates an incoming shared file (PDF-only by magic bytes and <= 100 MB),
/// asks for explicit confirmation before writing, then imports into the vault
/// and opens [DetailsScreen] with any extracted `siloed:v1` pre-fill.
class SharedImportScreen extends StatefulWidget {
  const SharedImportScreen({
    super.key,
    required this.session,
    required this.share,
  });

  final SessionController session;
  final IncomingShare share;

  @override
  State<SharedImportScreen> createState() => _SharedImportScreenState();
}

class _SharedImportScreenState extends State<SharedImportScreen> {
  UnlockedServices? _services;
  _Phase _phase = _Phase.confirming;
  _ShareFailure _failure = _ShareFailure.unreadable;
  bool _leaving = false;

  String get _displayFileName => widget.share.fileName.trim().isNotEmpty
      ? widget.share.fileName
      : 'shared.pdf';

  @override
  void initState() {
    super.initState();
    final services = widget.session.services;
    if (services == null) {
      // Locked meanwhile: nothing to import into.
      _leaving = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
      return;
    }
    _services = services;
    final failure = _validateShare(widget.share);
    if (failure != null) {
      _failure = failure;
      _phase = _Phase.failed;
    } else {
      _phase = _Phase.confirming;
    }
  }

  _ShareFailure? _validateShare(IncomingShare share) {
    switch (share.error) {
      case IncomingShareError.tooLarge:
        return _ShareFailure.tooLarge;
      case IncomingShareError.unreadable:
        return _ShareFailure.unreadable;
      case null:
        break;
    }
    final bytes = share.bytes;
    if (bytes == null || bytes.isEmpty) {
      return _ShareFailure.unreadable;
    }
    if (bytes.length > importLimitBytes) {
      return _ShareFailure.tooLarge;
    }
    // Deliberately omit fileName so only %PDF- magic bytes decide validity.
    if (sniffMime(bytes) != mimePdf) {
      return _ShareFailure.onlyPdf;
    }
    return null;
  }

  DetailsChange? _parseMetadataSafe(Uint8List bytes) {
    try {
      return parseIncomingMetadata(
        pdfBytes: bytes,
        extraText: widget.share.extraText,
        nowMs: widget.session.nowMs(),
      );
    } catch (e) {
      debugPrint('Shared metadata parsing failed (${e.runtimeType})');
      return null;
    }
  }

  Future<void> _confirm() async {
    if (_phase != _Phase.confirming) return;
    final services = _services;
    final bytes = widget.share.bytes;
    if (services == null || bytes == null) return;

    if (!widget.session.isUnlocked ||
        !identical(widget.session.services, services)) {
      _fail(_ShareFailure.locked);
      return;
    }

    setState(() => _phase = _Phase.importing);

    final prefill = _parseMetadataSafe(bytes);
    final List<String> savedIds;
    try {
      savedIds = await services.importer.importFiles([
        PickedFile(name: _displayFileName, bytes: bytes),
      ]);
    } on ImportClosedException {
      _fail(_ShareFailure.locked);
      return;
    } on FileTooLarge {
      _fail(_ShareFailure.tooLarge);
      return;
    } catch (e) {
      debugPrint('Shared import failed (${e.runtimeType})');
      _fail(_ShareFailure.saveFailed);
      return;
    }

    if (!mounted) return;
    if (savedIds.isEmpty) {
      _fail(_ShareFailure.saveFailed);
      return;
    }

    if (widget.session.isUnlocked &&
        identical(widget.session.services, services)) {
      await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => DetailsScreen(
            session: widget.session,
            documentIds: savedIds,
            prefill: prefill,
          ),
        ),
      );
      if (!mounted) return;
    }

    setState(() => _phase = _Phase.done);
  }

  void _fail(_ShareFailure failure) {
    if (!mounted) return;
    setState(() {
      _failure = failure;
      _phase = _Phase.failed;
    });
  }

  void _close() => Navigator.of(context).maybePop();

  @override
  Widget build(BuildContext context) {
    if (_leaving) {
      return const Scaffold(
        body: SafeArea(child: Center(child: CircularProgressIndicator())),
      );
    }
    final l10n = AppLocalizations.of(context);
    return PopScope(
      // No leaving while the file is being saved.
      canPop: _phase != _Phase.importing,
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    _phase == _Phase.done
                        ? l10n.importDoneTitle
                        : l10n.addDocument,
                    style: AppText.screenTitle,
                  ),
                ),
                const SizedBox(height: 18),
                ..._body(l10n),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _body(AppLocalizations l10n) {
    switch (_phase) {
      case _Phase.confirming:
        return [
          Text(l10n.importConfirmOne, style: AppText.body),
          const SizedBox(height: 16),
          _SharedPdfCard(fileName: _displayFileName),
          const SizedBox(height: 20),
          PrimaryButton(
            label: l10n.importAddOne,
            onPressed: () => unawaited(_confirm()),
          ),
          const SizedBox(height: 12),
          DialogCancelButton(label: l10n.cancel, onPressed: _close),
        ];
      case _Phase.importing:
        return [
          Semantics(
            liveRegion: true,
            child: Text(
              l10n.importSavingProgress(1, 1),
              style: AppText.body,
            ),
          ),
          const SizedBox(height: 16),
          const LinearProgressIndicator(),
        ];
      case _Phase.done:
        return [
          Text(l10n.importDoneCount(1), style: AppText.body),
          const SizedBox(height: 24),
          PrimaryButton(label: l10n.importDone, onPressed: _close),
        ];
      case _Phase.failed:
        return [
          Semantics(
            liveRegion: true,
            child: WarnBox(showIcon: true, child: Text(_failureText(l10n))),
          ),
          const SizedBox(height: 24),
          PrimaryButton(label: l10n.importDone, onPressed: _close),
        ];
    }
  }

  String _failureText(AppLocalizations l10n) => switch (_failure) {
    _ShareFailure.tooLarge => l10n.importTooBig,
    _ShareFailure.unreadable => l10n.sharedUnreadable,
    _ShareFailure.onlyPdf => l10n.sharedOnlyPdf,
    _ShareFailure.locked => l10n.notSavedLocked,
    _ShareFailure.saveFailed => l10n.importFailed,
  };
}

/// Bordered filename card matching `ImportScreen`'s confirmation layout.
class _SharedPdfCard extends StatelessWidget {
  const _SharedPdfCard({required this.fileName});

  final String fileName;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const ExcludeSemantics(
              child: Icon(
                Icons.picture_as_pdf_outlined,
                size: 22,
                color: AppColors.greenDark,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                fileName,
                style: AppText.bodyStrong,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

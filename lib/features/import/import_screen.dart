import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/info_box.dart';
import '../common/primary_button.dart';
import '../common/secondary_button.dart';
import '../common/warn_box.dart';
import '../details/details_screen.dart';
import '../export/share_copy_dialog.dart' show DialogCancelButton;
import '../unlock/session_controller.dart';
import '../unlock/unlocked_services.dart';
import 'file_picker_port.dart';
import 'import_flow.dart';
import 'import_service.dart' show ImportClosedException;
import 'mime_sniffer.dart' show mimePdf;

enum _Phase { picking, choosing, importing, done, failed }

/// Picks files from the phone and imports them: choose, (one document or
/// separate), progress, then a result with the gallery reminder for photos.
/// Opens the system picker at once; cancelling the picker closes the screen.
class ImportScreen extends StatefulWidget {
  const ImportScreen({
    super.key,
    required this.session,
    required this.picker,
    this.appendToDocumentId,
  });

  final SessionController session;
  final FilePickerPort picker;

  /// When set, the picked photos become new last pages of this document: no
  /// "one document or separate" choice, and anything but photos is refused.
  final String? appendToDocumentId;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  _Phase _phase = _Phase.picking;
  UnlockedServices? _services;
  ImportFlow? _flow;
  PickOutcome? _picked;
  ImportOutcome? _outcome;
  int _current = 0;
  int _total = 0;
  bool _oneDocument = false;
  bool _failedToPick = false;
  bool _onlyTooBig = false;
  bool _notPhotos = false;

  bool get _append => widget.appendToDocumentId != null;

  @override
  void initState() {
    super.initState();
    final services = widget.session.services;
    if (services == null) {
      // Locked meanwhile: nothing to import into.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
      return;
    }
    _services = services;
    _flow = ImportFlow(
      importer: services.importer,
      picker: widget.picker,
      cacheDir: widget.session.cacheDir,
      runExternal: widget.session.duringExternalActivity,
    );
    unawaited(_pick());
  }

  @override
  void dispose() {
    // Locked or closed while the choice was open: delete the copies.
    final picked = _picked;
    if (_phase == _Phase.choosing && picked != null) {
      unawaited(_flow?.discard(picked.items));
    }
    super.dispose();
  }

  Future<void> _pick() async {
    final flow = _flow!;
    final PickOutcome? picked;
    try {
      picked = await flow.pick();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failedToPick = true;
        _phase = _Phase.failed;
      });
      return;
    }
    if (!mounted) return;
    if (picked == null) {
      Navigator.of(context).pop();
      return;
    }
    _picked = picked;
    if (picked.items.isEmpty) {
      setState(() {
        _onlyTooBig = true;
        _phase = _Phase.failed;
      });
      return;
    }
    if (_append) {
      if (picked.items.any((i) => !i.isImage)) {
        // Only photos can be pages: nothing is added, every copy is deleted.
        _picked = null;
        await flow.discard(picked.items);
        if (!mounted) return;
        setState(() {
          _notPhotos = true;
          _phase = _Phase.failed;
        });
        return;
      }
      await _runAppend();
    } else {
      // Always confirm picked files (even a single file) before saving so an
      // accidental tap in the file picker can be cancelled cleanly.
      setState(() => _phase = _Phase.choosing);
    }
  }

  Future<void> _run({required bool oneDocument}) async {
    if (_phase != _Phase.choosing && _phase != _Phase.picking) return;
    final picked = _picked!;
    setState(() {
      _oneDocument = oneDocument;
      _phase = _Phase.importing;
      _current = 1;
      _total = oneDocument ? 1 : picked.items.length;
    });
    final outcome = await _flow!.run(
      picked.items,
      oneDocument: oneDocument,
      onProgress: (current, total) {
        if (!mounted) return;
        setState(() {
          _current = current;
          _total = total;
        });
      },
    );
    if (!mounted) return;
    if (outcome.savedIds.isNotEmpty &&
        widget.session.isUnlocked &&
        identical(widget.session.services, _services)) {
      await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => DetailsScreen(
            session: widget.session,
            documentIds: outcome.savedIds,
          ),
        ),
      );
      if (!mounted) return;
    }
    setState(() {
      _outcome = outcome;
      _phase = outcome.error == null ? _Phase.done : _Phase.failed;
    });
  }

  Future<void> _runAppend() async {
    final picked = _picked!;
    setState(() {
      _oneDocument = true;
      _phase = _Phase.importing;
      _current = 1;
      _total = 1;
    });
    final outcome = await _flow!.runAppend(
      widget.appendToDocumentId!,
      picked.items,
    );
    if (!mounted) return;
    setState(() {
      _outcome = outcome;
      _phase = outcome.error == null ? _Phase.done : _Phase.failed;
    });
  }

  void _cancelChoice() {
    final picked = _picked;
    if (picked != null) unawaited(_flow?.discard(picked.items));
    _picked = null;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopScope(
      // No leaving while files are being saved.
      canPop: _phase != _Phase.importing && _phase != _Phase.picking,
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _phase == _Phase.done
                      ? l10n.importDoneTitle
                      : _append
                      ? l10n.addPage
                      : l10n.addDocument,
                  style: AppText.screenTitle,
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
      case _Phase.picking:
        return const [Center(child: CircularProgressIndicator())];
      case _Phase.choosing:
        final picked = _picked!;
        final count = picked.items.length;
        final intro = picked.canCombine
            ? l10n.importChoiceIntro(count)
            : count == 1
            ? l10n.importConfirmOne
            : l10n.importConfirmMany(count);
        return [
          Text(intro, style: AppText.body),
          const SizedBox(height: 16),
          _PickedFilesList(items: picked.items),
          if (picked.tooBig > 0) ...[
            const SizedBox(height: 12),
            WarnBox(
              showIcon: true,
              child: Text(l10n.importSkippedTooBig(picked.tooBig)),
            ),
          ],
          const SizedBox(height: 20),
          if (picked.canCombine) ...[
            PrimaryButton(
              label: l10n.importOneDocument,
              icon: Icons.collections_outlined,
              onPressed: () => unawaited(_run(oneDocument: true)),
            ),
            const SizedBox(height: 12),
            SecondaryButton(
              label: l10n.importSeparate,
              icon: Icons.filter_none_rounded,
              onPressed: () => unawaited(_run(oneDocument: false)),
            ),
          ] else ...[
            PrimaryButton(
              label: count == 1
                  ? l10n.importAddOne
                  : l10n.importAddMany(count),
              onPressed: () => unawaited(_run(oneDocument: false)),
            ),
          ],
          const SizedBox(height: 12),
          DialogCancelButton(label: l10n.cancel, onPressed: _cancelChoice),
        ];
      case _Phase.importing:
        return [
          Semantics(
            liveRegion: true,
            child: Text(
              _oneDocument
                  ? l10n.importSavingAll
                  : l10n.importSavingProgress(_current, _total),
              style: AppText.body,
            ),
          ),
          const SizedBox(height: 16),
          const LinearProgressIndicator(),
        ];
      case _Phase.done:
        final outcome = _outcome!;
        return [
          Text(
            _append
                ? l10n.pagesAdded(outcome.saved)
                : l10n.importDoneCount(outcome.saved),
            style: AppText.body,
          ),
          if (outcome.photos) ...[
            const SizedBox(height: 16),
            InfoBox(child: Text(l10n.importGalleryReminder)),
          ],
          if ((_picked?.tooBig ?? 0) > 0) ...[
            const SizedBox(height: 16),
            WarnBox(
              showIcon: true,
              child: Text(l10n.importSkippedTooBig(_picked!.tooBig)),
            ),
          ],
          const SizedBox(height: 24),
          PrimaryButton(label: l10n.importDone, onPressed: _close),
        ];
      case _Phase.failed:
        return [
          WarnBox(showIcon: true, child: Text(_failureText(l10n))),
          if ((_outcome?.saved ?? 0) > 0 && _outcome!.photos) ...[
            const SizedBox(height: 16),
            InfoBox(child: Text(l10n.importGalleryReminder)),
          ],
          const SizedBox(height: 24),
          PrimaryButton(label: l10n.importDone, onPressed: _close),
        ];
    }
  }

  String _failureText(AppLocalizations l10n) {
    if (_failedToPick) return l10n.somethingWrong;
    if (_onlyTooBig) return l10n.importTooBig;
    if (_notPhotos) return l10n.addPagesOnlyPhotos;
    final outcome = _outcome!;
    if (_append) {
      final e = outcome.error;
      if (e is ImportClosedException) return l10n.notSavedLocked;
      if (e is StateError) return l10n.documentGone;
      return l10n.importFailed;
    }
    if (outcome.saved > 0) {
      return l10n.importPartial(outcome.saved, outcome.total);
    }
    return l10n.importFailed;
  }

  void _close() => Navigator.of(context).pop();
}

/// Bordered list of picked file names shown on the import confirmation screen
/// so the user can double-check what they selected before saving.
class _PickedFilesList extends StatelessWidget {
  const _PickedFilesList({required this.items});

  final List<PickedItem> items;

  IconData _iconFor(PickedItem item) {
    if (item.isImage) return Icons.image_outlined;
    if (item.mime == mimePdf) return Icons.picture_as_pdf_outlined;
    return Icons.insert_drive_file_outlined;
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              const Divider(height: 1, thickness: 1, color: AppColors.border),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      _iconFor(items[i]),
                      size: 22,
                      color: AppColors.greenDark,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      items[i].file.name,
                      style: AppText.bodyStrong,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

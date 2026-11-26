import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../ai/heic_decoder.dart';
import '../../ai/processing_queue.dart';
import '../../core/security/clipboard_guard.dart';
import '../../domain/models.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../capture/camera_port.dart';
import '../capture/check_page_corners.dart';
import '../common/app_dialog.dart';
import '../common/back_button_labeled.dart';
import '../common/category_label.dart';
import '../common/danger_button.dart';
import '../common/plain_text_button.dart';
import '../common/primary_button.dart';
import '../common/rotate_button.dart';
import '../common/secondary_button.dart';
import '../common/segmented_choice.dart';
import '../common/settings_list.dart';
import '../details/details_screen.dart';
import '../export/export_ports.dart';
import '../export/export_service.dart';
import '../export/print_dialog.dart';
import '../export/share_copy_dialog.dart';
import '../import/file_picker_port.dart';
import '../library/library_format.dart';
import '../unlock/session_controller.dart';
import '../unlock/unlocked_services.dart';
import 'date_suggestion_box.dart';
import 'label_editor.dart';
import 'page_pictures.dart';
import 'page_viewer.dart';
import 'pages_screen.dart';
import 'words_box.dart';

/// One document (handoff 6.7): the cleaned copy or the original photo, the
/// date suggestion, the details, the words found on it and "Move to trash".
///
/// Every edit is one `docs.update` of one field, so a processing job running
/// at the same time is never overwritten. A date that was only read from the
/// paper is saved ONLY when the person taps it: no timer, no save on leave,
/// none on lock. Nothing decrypted is written anywhere; pictures live in
/// memory and are given back when the screen goes (the lock pops this screen).
class DocumentScreen extends StatefulWidget {
  const DocumentScreen({
    super.key,
    required this.session,
    required this.documentId,
    required this.picker,
    required this.cameraFactory,
    this.clipboard,
    this.heic,
    this.sharePort,
    this.printPort,
  });

  final SessionController session;
  final String documentId;

  /// For "Change pages" (the Pages screen adds pages from the camera or phone).
  final FilePickerPort picker;
  final CameraPortFactory cameraFactory;

  /// Default: [ClipboardGuard.instance].
  final ClipboardGuard? clipboard;

  /// Default: the Android decoder. Tests pass a fake.
  final HeicDecoder? heic;

  /// Platform seam for Share a copy. Defaults to [PluginSharePort].
  final SharePort? sharePort;

  /// Platform seam for Print. Defaults to [PluginPrintPort].
  final PrintPort? printPort;

  @override
  State<DocumentScreen> createState() => _DocumentScreenState();
}

class _DocumentScreenState extends State<DocumentScreen> {
  UnlockedServices? _services;
  PagePictures? _pictures;
  final PageController _controller = PageController();
  StreamSubscription<QueueStatus>? _statusSub;
  QueueStatus _status = const QueueStatus(0, null);
  Timer? _reloadTimer;

  KeeperDocument? _doc;
  int? _pdfPages;
  bool _pdfFailed = false;
  bool _original = false;
  int _page = 0;
  bool _showAllWords = false;
  int _loadSeq = 0;
  bool _leaving = false;

  /// A turn this screen started is running (it may wait behind other queue
  /// work): Rotate shows "Please wait…" and Adjust corners and Change pages are
  /// off, so nothing is based on a turn that is about to change.
  bool _rotating = false;
  bool _printing = false;
  bool _sharing = false;

  bool get _exporting => _printing || _sharing;

  ClipboardGuard get _clipboard => widget.clipboard ?? ClipboardGuard.instance;
  SharePort get _sharePort => widget.sharePort ?? PluginSharePort();
  PrintPort get _printPort => widget.printPort ?? const PluginPrintPort();

  /// After every await: the same unlocked session, and this screen still here.
  bool get _alive {
    final s = widget.session;
    return mounted && s.isUnlocked && identical(s.services, _services);
  }

  @override
  void initState() {
    super.initState();
    final session = widget.session;
    final services = session.services;
    final vault = session.vault;
    if (services == null || vault == null) {
      _leaving = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
      return;
    }
    _services = services;
    _pictures = PagePictures(
      blobs: vault.blobs,
      heic: widget.heic ?? AndroidHeicDecoder(),
    );
    session.addListener(_onSession);
    _status = services.queue.currentStatus;
    _statusSub = services.queue.status.listen(_onStatus);
    unawaited(_load());
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSession);
    _statusSub?.cancel();
    _reloadTimer?.cancel();
    _controller.dispose();
    _pictures?.dispose();
    super.dispose();
  }

  // A lock pops this screen (app.dart); if something else keeps it for a
  // moment, nothing decrypted stays on it.
  void _onSession() {
    if (_alive || !mounted) return;
    _pictures?.dispose();
    setState(() => _doc = null);
  }

  void _onStatus(QueueStatus next) {
    final before = _status;
    _status = next;
    final id = widget.documentId;
    if (before.currentDocumentId == id && next.currentDocumentId != id) {
      _reloadTimer?.cancel();
      _reloadTimer = Timer(
        const Duration(milliseconds: 300),
        () => unawaited(_load()),
      );
    }
  }

  void _say(String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  /// The document is not there (or is in the trash): say so and go back.
  void _gone() {
    if (_leaving || !mounted) return;
    _leaving = true;
    final l10n = AppLocalizations.of(context);
    _say(l10n.documentGone);
    Navigator.of(context).maybePop();
  }

  Future<void> _load() async {
    final services = _services;
    final pictures = _pictures;
    if (services == null || pictures == null || _leaving) return;
    final seq = ++_loadSeq;
    try {
      final d = await services.docs.get(widget.documentId);
      if (!_alive || seq != _loadSeq) return;
      if (d.isTrashed) {
        _gone();
        return;
      }
      var pdfPages = _pdfPages;
      var pdfFailed = _pdfFailed;
      if (documentKind(d) == DocumentKind.pdf &&
          pdfPages == null &&
          !pdfFailed) {
        try {
          pdfPages = await pictures.pdfPageCount(d.pages.first.originalBlobId);
        } catch (e) {
          debugPrint('Opening the PDF failed (${e.runtimeType})');
          pdfFailed = true;
        }
        if (!_alive || seq != _loadSeq) return;
      }
      setState(() {
        _doc = d;
        _pdfPages = pdfPages;
        _pdfFailed = pdfFailed;
        _page = _page.clamp(0, math.max(0, _pageCount(d, pdfPages) - 1));
      });
    } on StateError {
      if (_alive) _gone();
    } catch (e) {
      debugPrint('Reading the document failed (${e.runtimeType})');
      if (mounted && _alive && _doc == null) {
        _say(AppLocalizations.of(context).somethingWrong);
      }
    }
  }

  int _pageCount(KeeperDocument d, int? pdfPages) =>
      documentKind(d) == DocumentKind.pdf ? (pdfPages ?? 1) : d.pages.length;

  /// One field changed, nothing else (a running job's work is kept).
  Future<void> _save(void Function(KeeperDocument d) change) async {
    final services = _services;
    if (services == null) return;
    try {
      final saved = await services.docs.update(widget.documentId, change);
      if (!_alive) return;
      if (saved == null || saved.isTrashed) {
        _gone();
        return;
      }
      // A reload that started before this save must not show the old value.
      _loadSeq++;
      setState(() => _doc = saved);
    } catch (e) {
      debugPrint('Saving the change failed (${e.runtimeType})');
      if (mounted && _alive) _say(AppLocalizations.of(context).somethingWrong);
    }
  }

  DateTime _today() =>
      DateTime.fromMillisecondsSinceEpoch(widget.session.nowMs());

  // ---- Editing ------------------------------------------------------------

  Future<void> _editDetails() async {
    if (_doc == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => DetailsScreen(
          session: widget.session,
          documentIds: [widget.documentId],
          editing: true,
        ),
      ),
    );
    if (saved == true && _alive) {
      _loadSeq++;
      await _load();
    }
  }

  Future<void> _pickDate(KeeperDocument d, {DateTime? start}) async {
    final today = _today();
    final initial =
        start ??
        (d.documentDateMs != null
            ? DateTime.fromMillisecondsSinceEpoch(d.documentDateMs!)
            : today);
    final picked = await pickDocumentDate(
      context,
      initial: initial,
      today: today,
    );
    if (picked == null || !_alive) return;
    await _setDate(picked);
  }

  /// The one place a date is saved: local midnight of the chosen day.
  Future<void> _setDate(DateTime day) => _save(
    (x) => x.documentDateMs = DateTime(
      day.year,
      day.month,
      day.day,
    ).millisecondsSinceEpoch,
  );

  // ---- Actions ------------------------------------------------------------

  /// Turns the page shown a quarter clockwise: the queue makes the cleaned copy
  /// again from the original (a few seconds), writing the new turn and the new
  /// copy together. The picture shown stays as it is until the new copy is
  /// there. The original is only read.
  Future<void> _rotate() async {
    final d = _doc;
    final services = _services;
    if (d == null || services == null || _rotating) return;
    if (_page < 0 || _page >= d.pages.length) return;
    final originalId = d.pages[_page].originalBlobId;
    final l10n = AppLocalizations.of(context);
    setState(() => _rotating = true);
    try {
      await services.queue.rotatePage(widget.documentId, originalId);
      if (!_alive) return;
      await _load();
      if (!_alive) return;
      final after = _doc;
      final i = after?.pages.indexWhere((p) => p.originalBlobId == originalId) ?? -1;
      if (i >= 0 && after!.pages[i].processingError != null) {
        _say(l10n.couldNotProcessPage);
      }
    } on QueueClosedException {
      // Locked: the lock pops this screen and nothing was changed.
    } on ArgumentError {
      if (_alive) await _load(); // the page is gone
    } on StateError {
      if (_alive) await _load(); // shows "gone" and goes back when it is
    } catch (e) {
      debugPrint('Turning the page failed (${e.runtimeType})');
      if (_alive) _say(l10n.somethingWrong);
    } finally {
      if (mounted) setState(() => _rotating = false);
    }
  }

  Future<void> _adjustCorners() async {
    final d = _doc;
    if (d == null) return;
    await checkPageCorners(
      context,
      session: widget.session,
      documentId: widget.documentId,
      pageIndex: _page,
      heic: widget.heic,
    );
    // Saved, cancelled or failed: read the document again either way.
    if (_alive) await _load();
  }

  /// Reorder, remove and add pages on their own screen; the document is read
  /// again when it comes back (the page shown is kept when it still exists).
  Future<void> _changePages() async {
    if (_doc == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PagesScreen(
          session: widget.session,
          documentId: widget.documentId,
          picker: widget.picker,
          cameraFactory: widget.cameraFactory,
        ),
      ),
    );
    if (_alive) await _load();
  }

  Future<void> _openFullScreen() async {
    final d = _doc;
    final pictures = _pictures;
    if (d == null || pictures == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => FullScreenPages(
          pictures: pictures,
          doc: d,
          pageCount: _pageCount(d, _pdfPages),
          original: _original,
          initialIndex: _page,
        ),
      ),
    );
  }

  Future<void> _copyWords(String text) async {
    final l10n = AppLocalizations.of(context);
    try {
      await _clipboard.copy(text);
    } catch (e) {
      debugPrint('Copying the words failed (${e.runtimeType})');
      if (mounted && _alive) _say(l10n.somethingWrong);
      return;
    }
    if (_alive) _say(l10n.copiedNote);
  }

  Future<void> _moveToTrash() async {
    final l10n = AppLocalizations.of(context);
    final yes = await showConfirmDialog(
      context,
      icon: Icons.delete_outline,
      iconColor: AppColors.danger,
      title: l10n.trashConfirmTitle,
      body: l10n.trashConfirmBody,
      confirmLabel: l10n.moveToTrash,
      danger: true,
    );
    if (!yes || !_alive) return;
    try {
      await _services!.docs.moveToTrash(widget.documentId);
    } on StateError {
      if (_alive) _gone();
      return;
    } catch (e) {
      debugPrint('Moving to trash failed (${e.runtimeType})');
      if (_alive) _say(l10n.somethingWrong);
      return;
    }
    if (!mounted || !_alive) return;
    _leaving = true;
    Navigator.of(context).pop();
  }

  Future<void> _shareDoc() async {
    final d = _doc;
    final vault = widget.session.vault;
    if (d == null || vault == null || _exporting) return;
    final l10n = AppLocalizations.of(context);
    final isImages = documentKind(d) == DocumentKind.images;
    final choice = await showShareCopyDialog(
      context,
      isImages: isImages,
      pageCount: d.pages.length,
    );
    if (choice == null || !_alive) return;
    setState(() => _sharing = true);
    try {
      final exporter = ExportService(
        blobs: vault.blobs,
        heic: widget.heic,
      );
      final shape = (isImages && choice.version == ExportVersion.cleaned)
          ? ExportShape.onePdf
          : ExportShape.separateFiles;
      final files = await exporter.build(d, choice.version, shape);
      if (!_alive) return;
      if (choice.destination == ShareCopyDestination.saveToDevice) {
        final saved = await _sharePort.saveFiles(
          files,
          cacheDir: widget.session.cacheDir,
          runExternal: widget.session.duringExternalActivity,
        );
        if (_alive && saved > 0) {
          _say(l10n.copySavedCount(saved));
        }
      } else {
        await _sharePort.shareFiles(
          files,
          cacheDir: widget.session.cacheDir,
          runExternal: widget.session.duringExternalActivity,
        );
      }
    } catch (e) {
      debugPrint('Sharing the document failed (${e.runtimeType})');
      if (_alive) _say(l10n.somethingWrong);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _printDoc() async {
    final d = _doc;
    final vault = widget.session.vault;
    if (d == null || vault == null || _exporting) return;
    final kind = documentKind(d);
    if (kind == DocumentKind.other) return;
    final l10n = AppLocalizations.of(context);
    final isImages = kind == DocumentKind.images;
    final result = await showPrintDialog(
      context,
      isImages: isImages,
      pageCount: d.pages.length,
    );
    if (result == null || !_alive) return;
    if (result is PrintSwitchToShare) {
      await _shareDoc();
      return;
    }
    final confirm = result as PrintConfirm;
    setState(() => _printing = true);
    try {
      final exporter = ExportService(
        blobs: vault.blobs,
        heic: widget.heic,
      );
      final files = await exporter.build(
        d,
        confirm.version,
        ExportShape.onePdf,
        pageIndices: isImages ? confirm.pageIndices : null,
      );
      if (!_alive || files.isEmpty) return;
      final file = files.first;
      await _printPort.printPdf(
        name: file.name,
        buildPdf: () => file.bytes,
        runExternal: widget.session.duringExternalActivity,
      );
    } catch (e) {
      debugPrint('Printing the document failed (${e.runtimeType})');
      if (_alive) _say(l10n.somethingWrong);
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  // ---- Build --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final d = _doc;
    final name = d == null || d.source.trim().isEmpty
        ? l10n.unnamedSource
        : d.source;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.border)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
                child: Row(
                  children: [
                    BackButtonLabeled(
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          d == null ? '' : name,
                          style: AppText.pageTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: d == null
                  ? const SizedBox.shrink()
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                      child: _content(context, d),
                    ),
            ),
            if (d != null) _actionBar(d, l10n),
          ],
        ),
      ),
    );
  }

  Widget _actionBar(KeeperDocument d, AppLocalizations l10n) {
    final kind = documentKind(d);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.paper,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (kind != DocumentKind.other) ...[
                Expanded(
                  child: PrimaryButton(
                    label: _printing ? l10n.pleaseWait : l10n.print,
                    icon: Icons.print_outlined,
                    height: 48,
                    fontSize: 15,
                    iconSize: 18,
                    onPressed: _exporting ? null : () => unawaited(_printDoc()),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: SecondaryButton(
                  label: _sharing ? l10n.pleaseWait : l10n.shareCopy,
                  icon: Icons.ios_share_rounded,
                  height: 48,
                  radius: 14,
                  fontSize: 15,
                  iconSize: 18,
                  onPressed: _exporting ? null : () => unawaited(_shareDoc()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, KeeperDocument d) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final kind = documentKind(d);
    final count = _pageCount(d, _pdfPages);
    final scaler = MediaQuery.textScalerOf(context);
    // Two lines of the segment text (17 sp) plus padding, so a long label
    // never gets cut at a large text size.
    final segmentHeight = math.max(48.0, scaler.scale(17) * 1.45 * 2 + 14);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (kind == DocumentKind.images) ...[
          SegmentedChoice<bool>(
            options: {false: l10n.cleanedCopy, true: l10n.originalPhoto},
            selected: _original,
            height: scaler.scale(17) > 20 ? segmentHeight : 48,
            onChanged: (v) => setState(() => _original = v),
          ),
          const SizedBox(height: 14),
        ],
        PageViewer(
          pictures: _pictures!,
          doc: d,
          pageCount: count,
          original: _original,
          controller: _controller,
          index: _page,
          onIndexChanged: (i) => setState(() => _page = i),
          onOpenFullScreen: _openFullScreen,
        ),
        if (kind == DocumentKind.images) ...[
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              RotateButton(
                label: _rotating ? l10n.pleaseWait : null,
                onPressed: _rotating ? null : _rotate,
              ),
              PlainTextButton(
                label: l10n.adjustCorners,
                onPressed: _rotating ? null : _adjustCorners,
              ),
              PlainTextButton(
                label: l10n.changePages,
                onPressed: _rotating ? null : _changePages,
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        if (d.documentDateMs == null && d.suggestedDateIso != null) ...[
          DateSuggestionBox(
            doc: d,
            today: _today(),
            onUse: _setDate,
            onPickAnother: (start) => _pickDate(d, start: start),
          ),
          const SizedBox(height: 14),
        ],
        _details(context, d, l10n, locale),
        if (kind != DocumentKind.other) ...[
          const SizedBox(height: 14),
          WordsBox(
            doc: d,
            onCopy: _copyWords,
            showAll: _showAllWords,
            onShowAll: () => setState(() => _showAllWords = true),
          ),
        ],
        const SizedBox(height: 14),
        DangerButton(label: l10n.moveToTrash, onPressed: _moveToTrash),
      ],
    );
  }

  Widget _details(
    BuildContext context,
    KeeperDocument d,
    AppLocalizations l10n,
    Locale locale,
  ) {
    final notSet = Text(
      l10n.notSetYet,
      style: AppText.bodyStrong.copyWith(color: AppColors.warnInk),
    );
    Widget value(String text) => Text(text, style: AppText.bodyStrong);
    final total = formatTotal(d.total);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsList(
          children: [
            _DetailRow(
              label: l10n.from,
              value: d.source.trim().isEmpty ? notSet : value(d.source),
            ),
            _DetailRow(
              label: l10n.dateOnDoc,
              value: d.documentDateMs == null
                  ? notSet
                  : value(formatDocDate(locale, d.documentDateMs!)),
            ),
            _DetailRow(
              label: l10n.total,
              value: total == null ? notSet : value(total),
            ),
            _DetailRow(
              label: l10n.kind,
              value: value(categoryLabel(l10n, d.category)),
            ),
            _DetailRow(
              label: l10n.addedToApp,
              value: Text(
                formatDocDate(locale, d.addedAtMs),
                style: AppText.body,
              ),
              minHeight: 56,
            ),
          ],
        ),
        const SizedBox(height: 10),
        SecondaryButton(
          label: l10n.editDetails,
          icon: Icons.edit_outlined,
          height: 52,
          onPressed: _editDetails,
        ),
      ],
    );
  }
}

/// One read-only row of the details list: a small label over the value.
class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.minHeight = 60,
  });

  final String label;
  final Widget value;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 14, 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppText.caption),
              value,
            ],
          ),
        ),
      ),
    );
  }
}

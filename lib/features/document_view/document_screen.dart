import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../ai/date_suggester.dart';
import '../../ai/heic_decoder.dart';
import '../../ai/processing_queue.dart';
import '../../core/security/clipboard_guard.dart';
import '../../domain/models.dart';
import '../../domain/settings_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../capture/camera_port.dart';
import '../capture/check_page_corners.dart';
import '../common/app_dialog.dart';
import '../common/back_button_labeled.dart';
import '../common/category_label.dart';
import '../common/danger_button.dart';
import '../common/info_box.dart';
import '../common/plain_text_button.dart';
import '../common/segmented_choice.dart';
import '../common/settings_list.dart';
import '../common/warn_box.dart';
import '../import/file_picker_port.dart';
import '../library/library_format.dart';
import '../unlock/session_controller.dart';
import '../unlock/unlocked_services.dart';
import 'label_editor.dart';
import 'page_pictures.dart';
import 'page_viewer.dart';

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
  });

  final SessionController session;
  final String documentId;

  /// For "Change pages" (Task 18c).
  final FilePickerPort picker;
  final CameraPortFactory cameraFactory;

  /// Default: [ClipboardGuard.instance].
  final ClipboardGuard? clipboard;

  /// Default: the Android decoder. Tests pass a fake.
  final HeicDecoder? heic;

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

  ClipboardGuard get _clipboard => widget.clipboard ?? ClipboardGuard.instance;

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
      setState(() => _doc = saved);
    } catch (e) {
      debugPrint('Saving the change failed (${e.runtimeType})');
      if (mounted && _alive) _say(AppLocalizations.of(context).somethingWrong);
    }
  }

  DateTime _today() =>
      DateTime.fromMillisecondsSinceEpoch(widget.session.nowMs());

  // ---- Editing ------------------------------------------------------------

  Future<void> _editSource(KeeperDocument d) async {
    final services = _services!;
    final counts = <String, int>{};
    try {
      for (final other in await services.docs.loadAll()) {
        final s = other.source.trim();
        if (!other.isTrashed && s.isNotEmpty) counts[s] = (counts[s] ?? 0) + 1;
      }
    } catch (e) {
      debugPrint('Reading the places used before failed (${e.runtimeType})');
    }
    if (!mounted || !_alive) return;
    final value = await editSource(
      context,
      current: d.source,
      sourceCounts: counts,
    );
    if (value == null || !_alive) return;
    await _save((x) => x.source = value);
  }

  Future<void> _editTotal(KeeperDocument d) async {
    final value = await editTotal(context, current: d.total);
    if (value == null || !_alive) return;
    await _save((x) => x.total = value);
  }

  Future<void> _editCategory(KeeperDocument d) async {
    final vault = widget.session.vault;
    if (vault == null) return;
    var categories = AppSettings.defaultCategories;
    try {
      categories = (await SettingsRepository(vault).load()).categories;
    } catch (e) {
      debugPrint('Reading the categories failed (${e.runtimeType})');
    }
    if (!mounted || !_alive) return;
    final value = await editCategory(
      context,
      current: d.category,
      categories: categories,
    );
    if (value == null || !_alive) return;
    await _save((x) => x.category = value);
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
    await _clipboard.copy(text);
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
          ],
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
              PlainTextButton(
                label: l10n.adjustCorners,
                onPressed: _adjustCorners,
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        if (d.documentDateMs == null && d.suggestedDateIso != null) ...[
          _dateBox(context, d),
          const SizedBox(height: 14),
        ],
        _details(context, d, l10n, locale),
        if (kind != DocumentKind.other) ...[
          const SizedBox(height: 14),
          _WordsBox(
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
    return SettingsList(
      children: [
        _DetailRow(
          label: l10n.from,
          value: d.source.trim().isEmpty ? notSet : value(d.source),
          onEdit: () => _editSource(d),
        ),
        _DetailRow(
          label: l10n.dateOnDoc,
          value: d.documentDateMs == null
              ? notSet
              : value(formatDocDate(locale, d.documentDateMs!)),
          onEdit: () => _pickDate(d),
        ),
        _DetailRow(
          label: l10n.total,
          value: total == null ? notSet : value(total),
          onEdit: () => _editTotal(d),
        ),
        _DetailRow(
          label: l10n.kind,
          value: value(categoryLabel(l10n, d.category)),
          onEdit: () => _editCategory(d),
        ),
        _DetailRow(
          label: l10n.addedToApp,
          value: Text(formatDocDate(locale, d.addedAtMs), style: AppText.body),
          minHeight: 56,
        ),
      ],
    );
  }

  Widget _dateBox(BuildContext context, KeeperDocument d) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final suggested = DateTime.tryParse(d.suggestedDateIso!);
    if (suggested == null) return const SizedBox.shrink();
    final day = DateTime(suggested.year, suggested.month, suggested.day);
    final other = d.suggestedDateAmbiguous
        ? otherReading(day, today: _today())
        : null;
    final raw = d.suggestedDateText;
    final style = AppText.body.copyWith(fontSize: 16, color: AppColors.warnInk);
    String show(DateTime x) => formatDocDate(locale, x.millisecondsSinceEpoch);

    Widget sentence() {
      if (raw == null || raw.isEmpty) {
        return Text(l10n.dateSuggestNoText, style: style);
      }
      final full = l10n.dateSuggest(raw);
      final at = full.indexOf(raw);
      if (at < 0) return Text(full, style: style);
      return Text.rich(
        TextSpan(
          style: style,
          children: [
            TextSpan(text: full.substring(0, at)),
            TextSpan(
              text: raw,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(text: full.substring(at + raw.length)),
          ],
        ),
      );
    }

    return WarnBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sentence(),
          if (other != null) ...[
            const SizedBox(height: 10),
            Text(l10n.dateTwoReadings, style: style),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _DateBoxButton(
                label: l10n.useDate(show(day)),
                filled: true,
                onPressed: () => _setDate(day),
              ),
              if (other != null)
                _DateBoxButton(
                  label: l10n.useDate(show(other)),
                  filled: false,
                  onPressed: () => _setDate(other),
                ),
              _DateBoxButton(
                label: l10n.pickAnotherDate,
                filled: false,
                onPressed: () => _pickDate(d, start: day),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One row of the details list: a small label over the value, "Edit" on the
/// right (not on the last row). The Edit button is read out with its row.
class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.onEdit,
    this.minHeight = 60,
  });

  final String label;
  final Widget value;
  final VoidCallback? onEdit;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          14,
          6,
          onEdit == null ? 14 : 6,
          6,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: AppText.caption),
                  value,
                ],
              ),
            ),
            if (onEdit != null) ...[
              const SizedBox(width: 10),
              Semantics(
                button: true,
                excludeSemantics: true,
                label: '${l10n.edit} $label',
                onTap: onEdit,
                child: PlainTextButton(
                  label: l10n.edit,
                  fontSize: 16,
                  onPressed: onEdit,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DateBoxButton extends StatelessWidget {
  const _DateBoxButton({
    required this.label,
    required this.filled,
    required this.onPressed,
  });

  final String label;
  final bool filled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final text = AppText.button.copyWith(fontSize: 17);
    const padding = EdgeInsets.symmetric(horizontal: 16, vertical: 8);
    final child = Text(label, textAlign: TextAlign.center);
    return filled
        ? FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.green,
              foregroundColor: AppColors.onGreen,
              minimumSize: const Size(48, 48),
              padding: padding,
              shape: shape,
              textStyle: text,
            ),
            child: child,
          )
        : OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.warnInk,
              minimumSize: const Size(48, 48),
              padding: padding,
              shape: shape,
              side: const BorderSide(color: AppColors.warnInk, width: 1.5),
              textStyle: text,
            ),
            child: child,
          );
  }
}

/// "Words found on it" (handoff 6.7.2.5).
class _WordsBox extends StatelessWidget {
  const _WordsBox({
    required this.doc,
    required this.onCopy,
    required this.showAll,
    required this.onShowAll,
  });

  final KeeperDocument doc;
  final Future<void> Function(String text) onCopy;
  final bool showAll;
  final VoidCallback onShowAll;

  static const int _previewLines = 6;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final reading = doc.pages.any(
      (p) => p.thumbBlobId == null && p.processingError == null,
    );
    final text = [
      for (final p in doc.pages)
        if (p.ocrText.trim().isNotEmpty) p.ocrText.trimRight(),
    ].join('\n\n');
    final lines = text.split('\n');
    final cut = !showAll && lines.length > _previewLines;
    final shown = cut ? lines.take(_previewLines).join('\n') : text;
    final canCopy = !reading && text.isNotEmpty;
    return InfoBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(l10n.wordsFound, style: AppText.section),
                ),
              ),
              if (canCopy)
                PlainTextButton(
                  label: l10n.copy,
                  icon: Icons.content_copy_rounded,
                  fontSize: 16,
                  onPressed: () => unawaited(onCopy(text)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (reading)
            Text(l10n.stillReading, style: AppText.body)
          else if (text.isEmpty)
            Text(l10n.noWordsFound, style: AppText.body)
          else ...[
            Text(shown, style: AppText.mono),
            if (cut)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: PlainTextButton(
                  label: l10n.showAll,
                  fontSize: 16,
                  onPressed: onShowAll,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

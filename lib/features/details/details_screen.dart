import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ai/processing_queue.dart';
import '../../domain/document_repository.dart';
import '../../domain/models.dart';
import '../../domain/settings_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/back_button_labeled.dart';
import '../common/category_label.dart';
import '../common/info_box.dart';
import '../common/labeled_input.dart';
import '../common/plain_text_button.dart';
import '../common/primary_button.dart';
import '../common/warn_box.dart';
import '../document_view/date_suggestion_box.dart';
import '../document_view/label_editor.dart';
import '../document_view/page_pictures.dart' show DocumentKind, documentKind;
import '../library/filter_contents.dart' show FilterChipButton;
import '../library/library_format.dart';
import '../unlock/session_controller.dart';
import '../unlock/unlocked_services.dart';
import 'details_change.dart';

/// One shared details form (Task 18d-3 rulings 19–22, 25), used in three
/// places: right after importing files, right after camera "Save document",
/// and when tapping "Edit details" in the document view.
///
/// Pops `true` when something was written, `false` otherwise (Skip, Cancel,
/// Back, or Save with nothing changed). Never writes anything until "Save" is
/// tapped. Inputs keep keyboard learning off (`incognito: true`).
typedef DetailsSaver =
    Future<void> Function(
      DocumentRepository docs,
      List<String> documentIds,
      DetailsChange change, {
      required bool Function() alive,
    });

class DetailsScreen extends StatefulWidget {
  const DetailsScreen({
    super.key,
    required this.session,
    required this.documentIds,
    this.editing = false,
    this.prefill,
    this.saver = saveDetails,
  }) : assert(documentIds.length > 0),
       assert(!editing || documentIds.length == 1),
       assert(!editing || prefill == null);

  final SessionController session;

  /// One or more saved document ids, in the order they were added.
  final List<String> documentIds;

  /// False right after adding; true when editing an existing document.
  final bool editing;

  /// Optional metadata pre-filled for explicit user review when adding.
  final DetailsChange? prefill;

  /// Writer for [DetailsChange]; defaults to [saveDetails].
  final DetailsSaver saver;

  @override
  State<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends State<DetailsScreen> {
  UnlockedServices? _services;
  StreamSubscription<QueueStatus>? _statusSub;
  QueueStatus _status = const QueueStatus(0, null);
  Timer? _reloadTimer;

  final TextEditingController _source = TextEditingController();
  final TextEditingController _total = TextEditingController();
  final FocusNode _sourceFocus = FocusNode();
  final FocusNode _totalFocus = FocusNode();

  bool _loaded = false;
  bool _hasPrefill = false;
  bool _saving = false;
  bool _saveFailed = false;
  bool _leaving = false;

  List<String> _categories = AppSettings.defaultCategories;
  Map<String, int> _sourceCounts = const {};
  KeeperDocument? _doc;

  String _initSource = '';
  String _initTotal = '';
  String? _initCategory;
  int? _initDateMs;

  String? _category;
  int? _dateMs;

  bool get _isSingle => widget.documentIds.length == 1;

  /// After every await: the same unlocked session, and this screen still here.
  bool get _alive {
    final s = widget.session;
    return mounted && s.isUnlocked && identical(s.services, _services);
  }

  @override
  void initState() {
    super.initState();
    final services = widget.session.services;
    final vault = widget.session.vault;
    if (services == null || vault == null) {
      _leaving = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop(false);
      });
      return;
    }
    _services = services;
    widget.session.addListener(_onSession);
    _sourceFocus.addListener(_onSourceFocus);
    if (_isSingle) {
      _status = services.queue.currentStatus;
      _statusSub = services.queue.status.listen(_onStatus);
    }
    unawaited(_loadInitial());
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSession);
    _sourceFocus.removeListener(_onSourceFocus);
    _statusSub?.cancel();
    _reloadTimer?.cancel();
    _source.dispose();
    _total.dispose();
    _sourceFocus.dispose();
    _totalFocus.dispose();
    super.dispose();
  }

  void _onSession() {
    if (_alive || !mounted) return;
    setState(() => _doc = null);
  }

  void _onSourceFocus() {
    if (mounted) setState(() {});
  }

  void _onStatus(QueueStatus next) {
    final before = _status;
    _status = next;
    final id = widget.documentIds.single;
    if (before.currentDocumentId == id && next.currentDocumentId != id) {
      _reloadTimer?.cancel();
      _reloadTimer = Timer(
        const Duration(milliseconds: 300),
        () => unawaited(_reloadDoc()),
      );
    }
  }

  Future<void> _loadInitial() async {
    final services = _services!;
    final vault = widget.session.vault;
    if (vault == null) return;

    var categories = AppSettings.defaultCategories;
    try {
      categories = (await SettingsRepository(vault).load()).categories;
    } catch (e) {
      debugPrint('Reading the categories failed (${e.runtimeType})');
    }
    if (!_alive) return;

    final counts = <String, int>{};
    try {
      for (final other in await services.docs.loadAll()) {
        final s = other.source.trim();
        if (!other.isTrashed && s.isNotEmpty) {
          counts[s] = (counts[s] ?? 0) + 1;
        }
      }
    } catch (e) {
      debugPrint('Reading the places used before failed (${e.runtimeType})');
    }
    if (!_alive) return;

    KeeperDocument? doc;
    if (_isSingle) {
      try {
        doc = await services.docs.get(widget.documentIds.single);
      } on StateError {
        doc = null;
      } catch (e) {
        debugPrint('Reading the document failed (${e.runtimeType})');
        doc = null;
      }
      if (!_alive) return;
      if (widget.editing && (doc == null || doc.isTrashed)) {
        _gone();
        return;
      }
      if (doc != null && doc.isTrashed) doc = null;
    }

    var hasPrefill = false;
    if (widget.editing && doc != null) {
      _initSource = doc.source;
      _initTotal = doc.total;
      _initCategory = doc.category;
      _initDateMs = doc.documentDateMs;
      _source.text = doc.source;
      _total.text = doc.total;
      _category = doc.category;
      _dateMs = doc.documentDateMs;
    } else {
      _initSource = '';
      _initTotal = '';
      _initCategory = null;
      _initDateMs = null;
      final prefill = widget.prefill;
      if (prefill != null) {
        hasPrefill = _applyPrefill(prefill, categories);
      }
    }

    setState(() {
      _categories = categories;
      _sourceCounts = counts;
      _doc = doc;
      _hasPrefill = hasPrefill;
      _loaded = true;
    });
  }

  /// Populates form controls from [prefill] while keeping `_init*` baselines
  /// empty so nothing is written until Save. Returns true if any field applied.
  bool _applyPrefill(DetailsChange prefill, List<String> categories) {
    var applied = false;

    final source = prefill.source?.trim();
    if (source != null && source.isNotEmpty) {
      _source.text = source;
      applied = true;
    }

    final rawTotal = prefill.total;
    if (rawTotal != null) {
      final normalized = normalizeTotal(rawTotal);
      if (normalized != null && normalized.isNotEmpty) {
        _total.text = normalized;
        applied = true;
      }
    }

    final rawCategory = prefill.category?.trim().toLowerCase();
    if (rawCategory != null && rawCategory.isNotEmpty) {
      for (final c in categories) {
        if (c.toLowerCase() == rawCategory) {
          _category = c;
          applied = true;
          break;
        }
      }
    }

    final rawDateMs = prefill.documentDateMs;
    if (rawDateMs != null) {
      final dt = DateTime.fromMillisecondsSinceEpoch(rawDateMs);
      final day = DateTime(dt.year, dt.month, dt.day);
      final now = _today();
      final todayMidnight = DateTime(now.year, now.month, now.day);
      if (!day.isBefore(DateTime(1900)) && !day.isAfter(todayMidnight)) {
        _dateMs = day.millisecondsSinceEpoch;
        applied = true;
      }
    }

    return applied;
  }

  /// Re-reads the single document after a queue job ends so a newly read date
  /// suggestion appears, without touching anything the person typed.
  Future<void> _reloadDoc() async {
    final services = _services;
    if (services == null || !_isSingle || !_alive) return;
    try {
      final d = await services.docs.get(widget.documentIds.single);
      if (!_alive) return;
      if (d.isTrashed) return;
      setState(() => _doc = d);
    } catch (e) {
      debugPrint('Reloading the document failed (${e.runtimeType})');
    }
  }

  void _gone() {
    if (_leaving || !mounted) return;
    _leaving = true;
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(l10n.documentGone)));
    Navigator.of(context).pop(false);
  }

  DateTime _today() =>
      DateTime.fromMillisecondsSinceEpoch(widget.session.nowMs());

  DateTime? _suggestedDay() {
    final iso = _doc?.suggestedDateIso;
    if (iso == null) return null;
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return null;
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  Future<void> _pickDate({DateTime? start}) async {
    _sourceFocus.unfocus();
    _totalFocus.unfocus();
    final today = _today();
    final initial =
        start ??
        (_dateMs != null
            ? DateTime.fromMillisecondsSinceEpoch(_dateMs!)
            : _suggestedDay() ?? today);
    final picked = await pickDocumentDate(
      context,
      initial: initial,
      today: today,
    );
    if (picked == null || !_alive) return;
    setState(() {
      _dateMs = DateTime(
        picked.year,
        picked.month,
        picked.day,
      ).millisecondsSinceEpoch;
      _saveFailed = false;
    });
  }

  void _useSuggestedDate(DateTime day) {
    setState(() {
      _dateMs = DateTime(day.year, day.month, day.day).millisecondsSinceEpoch;
      _saveFailed = false;
    });
  }

  DetailsChange _buildChange(String normalizedTotal) {
    final trimmedSource = _source.text.trim();
    return DetailsChange(
      source: trimmedSource != _initSource ? trimmedSource : null,
      total: normalizedTotal != _initTotal ? normalizedTotal : null,
      category: _category != _initCategory ? _category : null,
      documentDateMs: _dateMs != _initDateMs ? _dateMs : null,
    );
  }

  Future<void> _save() async {
    final services = _services;
    if (services == null || _saving || !_loaded) return;
    final normalizedTotal = normalizeTotal(_total.text);
    if (normalizedTotal == null) return;
    final change = _buildChange(normalizedTotal);
    if (change.isEmpty) {
      Navigator.of(context).pop(false);
      return;
    }
    _sourceFocus.unfocus();
    _totalFocus.unfocus();
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    try {
      await widget.saver(
        services.docs,
        widget.documentIds,
        change,
        alive: () => _alive,
      );
      if (!mounted || !_alive) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('Saving the details failed (${e.runtimeType})');
      if (!_alive) return;
      setState(() {
        _saving = false;
        _saveFailed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final normalizedTotal = normalizeTotal(_total.text);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving && mounted) {
          Navigator.of(context).pop(false);
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.editing) _appBar(l10n),
              Expanded(
                child: !_loaded
                    ? const Center(child: CircularProgressIndicator())
                    : SingleChildScrollView(
                        padding: widget.editing
                            ? const EdgeInsets.fromLTRB(20, 14, 20, 20)
                            : const EdgeInsets.fromLTRB(20, 18, 20, 20),
                        child: _form(context, l10n, normalizedTotal),
                      ),
              ),
              if (_loaded && !keyboardOpen)
                _bottomBar(l10n, normalizedTotal != null),
            ],
          ),
        ),
      ),
    );
  }

  Widget _appBar(AppLocalizations l10n) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
        child: Row(
          children: [
            BackButtonLabeled(
              onPressed: _saving ? null : () => Navigator.of(context).pop(false),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  l10n.editDetails,
                  style: AppText.pageTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _form(
    BuildContext context,
    AppLocalizations l10n,
    String? normalizedTotal,
  ) {
    final locale = Localizations.localeOf(context);
    final suggestions = _sourceFocus.hasFocus
        ? sourceSuggestions(_source.text, _sourceCounts)
        : const <String>[];
    final currentCat = _initCategory;
    final categoryKeys = [
      ..._categories,
      if (widget.editing &&
          currentCat != null &&
          !_categories.contains(currentCat))
        currentCat,
    ];
    final doc = _doc;
    final showDateHelper =
        _isSingle && _dateMs == null && doc != null && doc.documentDateMs == null;
    final showSuggestion = showDateHelper && doc.suggestedDateIso != null;
    final showReading =
        showDateHelper &&
        !showSuggestion &&
        documentKind(doc) != DocumentKind.other &&
        doc.pages.any(
          (p) => p.thumbBlobId == null && p.processingError == null,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.editing) ...[
          Semantics(
            header: true,
            child: Text(l10n.addDetails, style: AppText.screenTitle),
          ),
          const SizedBox(height: 8),
          Text(
            _isSingle
                ? l10n.detailsIntroOne
                : l10n.detailsIntroMany(widget.documentIds.length),
            style: AppText.body.copyWith(color: AppColors.inkMuted),
          ),
          if (_hasPrefill) ...[
            const SizedBox(height: 14),
            InfoBox(child: Text(l10n.detailsPrefilledNote)),
          ],
          const SizedBox(height: 18),
        ],
        LabeledInput(
          label: l10n.from,
          controller: _source,
          focusNode: _sourceFocus,
          incognito: true,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() => _saveFailed = false),
          onSubmitted: (_) => _sourceFocus.unfocus(),
        ),
        if (suggestions.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(l10n.usedBefore, style: AppText.bodyStrong),
          const SizedBox(height: 6),
          for (final s in suggestions)
            _SuggestionRow(
              label: s,
              onTap: () {
                _source.value = TextEditingValue(
                  text: s,
                  selection: TextSelection.collapsed(offset: s.length),
                );
                _sourceFocus.unfocus();
                setState(() => _saveFailed = false);
              },
            ),
        ],
        const SizedBox(height: 18),
        Text(l10n.dateOnDoc, style: AppText.bodyStrong),
        const SizedBox(height: 6),
        Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 6, 6),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.borderStrong, width: 1.5),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              _dateMs == null
                  ? Text(
                      l10n.notSetYet,
                      style: AppText.bodyStrong.copyWith(
                        color: AppColors.warnInk,
                      ),
                    )
                  : Text(
                      formatDocDate(locale, _dateMs!),
                      style: AppText.bodyStrong,
                    ),
              PlainTextButton(
                label: l10n.pickDate,
                fontSize: 16,
                onPressed: _saving ? null : () => unawaited(_pickDate()),
              ),
            ],
          ),
        ),
        if (showSuggestion) ...[
          const SizedBox(height: 10),
          DateSuggestionBox(
            doc: doc,
            today: _today(),
            onUse: _useSuggestedDate,
            onPickAnother: (start) => unawaited(_pickDate(start: start)),
          ),
        ] else if (showReading) ...[
          const SizedBox(height: 10),
          InfoBox(child: Text(l10n.detailsReading)),
        ],
        const SizedBox(height: 18),
        LabeledInput(
          label: l10n.total,
          controller: _total,
          focusNode: _totalFocus,
          incognito: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          helper: l10n.totalHelper,
          helperStyle: normalizedTotal == null
              ? InputHelperStyle.warn
              : InputHelperStyle.normal,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() => _saveFailed = false),
          onSubmitted: (_) => _totalFocus.unfocus(),
        ),
        const SizedBox(height: 18),
        Text(l10n.kind, style: AppText.bodyStrong),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final key in categoryKeys)
              FilterChipButton(
                label: categoryLabel(l10n, key),
                selected: _category == key,
                onTap: () {
                  if (_saving) return;
                  _sourceFocus.unfocus();
                  _totalFocus.unfocus();
                  setState(() {
                    _category = key;
                    _saveFailed = false;
                  });
                },
              ),
          ],
        ),
      ],
    );
  }

  Widget _bottomBar(AppLocalizations l10n, bool totalValid) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.paper,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_saveFailed) ...[
              Semantics(
                liveRegion: true,
                child: WarnBox(showIcon: true, child: Text(l10n.detailsNotSaved)),
              ),
              const SizedBox(height: 10),
            ],
            PrimaryButton(
              label: _saving ? l10n.pleaseWait : l10n.save,
              onPressed: (_saving || !totalValid)
                  ? null
                  : () => unawaited(_save()),
            ),
            const SizedBox(height: 4),
            Center(
              child: PlainTextButton(
                label: widget.editing ? l10n.cancel : l10n.skipForNow,
                onPressed: _saving
                    ? null
                    : () => Navigator.of(context).pop(false),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        button: true,
        excludeSemantics: true,
        label: label,
        onTap: onTap,
        child: Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.border, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Text(label, style: AppText.body),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

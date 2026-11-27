import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../backup/backup_ports.dart';
import '../backup/backup_screen.dart';
import '../capture/camera_port.dart';
import '../capture/capture_flow.dart';
import '../common/app_dialog.dart';
import '../common/category_label.dart';
import '../common/danger_button.dart';
import '../common/plain_text_button.dart';
import '../common/primary_button.dart';
import '../details/details_screen.dart';
import '../document_view/document_screen.dart';
import '../import/add_document_sheet.dart';
import '../import/file_picker_port.dart';
import '../import/import_screen.dart';
import '../settings/settings_screen.dart';
import '../unlock/session_controller.dart';
import 'active_filter_chip.dart';
import 'doc_card.dart';
import 'filter_sheet.dart';
import 'filter_sidebar.dart';
import 'library_controller.dart';
import 'library_format.dart';
import 'thumbnail_cache.dart';

/// The home screen (layout C, handoff 6.4): header, search, filters, the
/// result line, the card grid and the "Add document" bar. On wide screens the
/// filters are a sidebar; on a phone they open from the "Filters" button.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.session,
    required this.picker,
    required this.cameraFactory,
    this.backupPort = const PluginBackupFilePort(),
    this.onOpenDocument,
    this.thumbnails,
    this.reloadTrigger,
  });

  final SessionController session;
  final FilePickerPort picker;
  final CameraPortFactory cameraFactory;
  final BackupFilePort backupPort;

  /// For tests: called instead of opening the document view, with the id of a
  /// tapped document that does not need its corners checked (or of a document
  /// just saved from the camera). The library reads the documents again when
  /// it returns.
  final FutureOr<void> Function(String documentId)? onOpenDocument;

  /// For tests: the cache the screen uses (default: a new 200-entry cache).
  final ThumbnailCache? thumbnails;

  /// Optional trigger whose notifications reload documents from the vault
  /// (for example after an incoming share import finishes).
  final Listenable? reloadTrigger;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  late final LibraryController _controller;
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  bool _selecting = false;
  final Set<String> _selectedIds = <String>{};
  bool _trashing = false;

  @override
  void initState() {
    super.initState();
    _controller = LibraryController(
      session: widget.session,
      thumbnails: widget.thumbnails,
    );
    _controller.addListener(_onControllerChanged);
    widget.reloadTrigger?.addListener(_onReloadTrigger);
    unawaited(_controller.reload());
  }

  @override
  void didUpdateWidget(covariant LibraryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.reloadTrigger, widget.reloadTrigger)) {
      oldWidget.reloadTrigger?.removeListener(_onReloadTrigger);
      widget.reloadTrigger?.addListener(_onReloadTrigger);
    }
  }

  void _onReloadTrigger() {
    if (!mounted) return;
    unawaited(_controller.reload());
  }

  void _onControllerChanged() {
    if (!mounted || !_selecting) return;
    if (!_trashing && _controller.loaded && _controller.isEmpty) {
      setState(() {
        _selecting = false;
        _selectedIds.clear();
      });
      return;
    }
    final visible = {for (final d in _controller.results) d.id};
    final before = _selectedIds.length;
    _selectedIds.retainAll(visible);
    if (_selectedIds.length != before) {
      setState(() {});
    }
  }

  Set<String> _visibleSelectedIds() {
    final visible = {for (final d in _controller.results) d.id};
    return _selectedIds.intersection(visible);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The search also finds the category's name in the active language.
    _controller.categoryLabels = categoryLabels(AppLocalizations.of(context));
  }

  @override
  void dispose() {
    widget.reloadTrigger?.removeListener(_onReloadTrigger);
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    _searchFocus.unfocus();
    final choice = await showAddDocumentSheet(context);
    if (choice == null || !mounted) return;
    switch (choice) {
      case AddDocumentChoice.takePhoto:
        // "Save document" pops with the new document's id: offer the details
        // form, then show that document.
        final id = await Navigator.of(context).push<String>(
          MaterialPageRoute<String>(
            builder: (_) => CaptureFlowScreen(
              session: widget.session,
              cameraFactory: widget.cameraFactory,
            ),
          ),
        );
        if (id != null && mounted && widget.session.isUnlocked) {
          await Navigator.of(context).push<bool>(
            MaterialPageRoute<bool>(
              builder: (_) => DetailsScreen(
                session: widget.session,
                documentIds: [id],
              ),
            ),
          );
          if (mounted && widget.session.isUnlocked) await _showDocument(id);
        }
      case AddDocumentChoice.fromPhone:
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) =>
                ImportScreen(session: widget.session, picker: widget.picker),
          ),
        );
    }
    if (mounted) await _controller.reload();
  }

  /// The document view of [id] (or the test seam), until the person goes back.
  Future<void> _showDocument(String id) async {
    final open = widget.onOpenDocument;
    if (open != null) {
      await open(id);
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => DocumentScreen(
          session: widget.session,
          documentId: id,
          picker: widget.picker,
          cameraFactory: widget.cameraFactory,
        ),
      ),
    );
  }

  // Settings holds Backup, Kinds, Sort, and Trash: reload on return.
  Future<void> _openSettings() async {
    _searchFocus.unfocus();
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          session: widget.session,
          backupPort: widget.backupPort,
        ),
      ),
    );
    if (mounted) await _controller.reload();
  }

  Future<void> _confirmLock() async {
    _searchFocus.unfocus();
    final l10n = AppLocalizations.of(context);
    final confirmed = await showConfirmDialog(
      context,
      icon: Icons.lock_outline_rounded,
      iconBackground: AppColors.greenTint,
      iconColor: AppColors.greenDark,
      title: l10n.lockConfirmTitle,
      body: l10n.lockConfirmBody,
      confirmLabel: l10n.lock,
    );
    if (confirmed && mounted) widget.session.lock();
  }

  Future<void> _openBackup() async {
    _searchFocus.unfocus();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => BackupScreen(
          session: widget.session,
          backupPort: widget.backupPort,
        ),
      ),
    );
    if (mounted) await _controller.reload();
  }

  Future<void> _open(KeeperDocument d) async {
    _searchFocus.unfocus();
    // Always open the document view directly; Adjust corners stays optional
    // inside the document view whenever the user wants to crop a page.
    await _showDocument(d.id);
    if (mounted) await _controller.reload();
  }

  void _clearEverything() {
    _search.clear();
    _controller.clearEverything();
  }

  void _enterSelection() {
    if (_trashing) return;
    _searchFocus.unfocus();
    setState(() {
      _selecting = true;
      _selectedIds.clear();
    });
  }

  void _exitSelection() {
    if (_trashing) return;
    setState(() {
      _selecting = false;
      _selectedIds.clear();
    });
  }

  void _onLongPressDoc(String id) {
    if (_trashing) return;
    _searchFocus.unfocus();
    setState(() {
      _selecting = true;
      _selectedIds
        ..clear()
        ..add(id);
    });
  }

  void _toggleSelect(String id) {
    if (_trashing) return;
    setState(() {
      if (!_selectedIds.remove(id)) {
        _selectedIds.add(id);
      }
    });
  }

  void _selectAllVisible() {
    if (_trashing) return;
    setState(() {
      _selectedIds
        ..clear()
        ..addAll(_controller.results.map((d) => d.id));
    });
  }

  void _clearSelection() {
    if (_trashing) return;
    setState(() => _selectedIds.clear());
  }

  Future<void> _confirmTrashSelected() async {
    if (_trashing) return;
    final ids = _visibleSelectedIds().toList();
    final services = widget.session.services;
    if (ids.isEmpty || services == null || !widget.session.isUnlocked) return;
    _searchFocus.unfocus();
    final l10n = AppLocalizations.of(context);
    final yes = await showConfirmDialog(
      context,
      icon: Icons.delete_outline,
      iconColor: AppColors.danger,
      title: l10n.trashManyConfirmTitle(ids.length),
      body: l10n.trashConfirmBody,
      confirmLabel: l10n.moveToTrash,
      danger: true,
    );
    if (!yes ||
        !mounted ||
        !widget.session.isUnlocked ||
        !identical(widget.session.services, services)) {
      return;
    }

    setState(() => _trashing = true);
    var moved = 0;
    Object? unexpectedError;
    try {
      for (final id in ids) {
        if (!mounted ||
            !widget.session.isUnlocked ||
            !identical(widget.session.services, services)) {
          break;
        }
        try {
          await services.docs.moveToTrash(id);
          moved++;
        } on StateError {
          // Document disappeared concurrently; skip so remaining docs still trash.
        } catch (e) {
          debugPrint('Moving document to trash failed (${e.runtimeType})');
          unexpectedError ??= e;
        }
      }
      if (mounted &&
          widget.session.isUnlocked &&
          identical(widget.session.services, services)) {
        await _controller.reload();
      }
    } finally {
      if (mounted) {
        setState(() {
          _trashing = false;
          _selecting = false;
          _selectedIds.clear();
        });
      }
    }
    if (!mounted ||
        !widget.session.isUnlocked ||
        !identical(widget.session.services, services)) {
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    final msgL10n = AppLocalizations.of(context);
    if (unexpectedError != null) {
      messenger?.showSnackBar(SnackBar(content: Text(msgL10n.somethingWrong)));
    } else if (moved > 0) {
      messenger?.showSnackBar(
        SnackBar(content: Text(msgL10n.movedToTrashCount(moved))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= sidebarBreakpoint;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selecting && !_trashing) _exitSelection();
      },
      child: Scaffold(
        body: SafeArea(
          child: ListenableBuilder(
            listenable: _controller,
            builder: (context, _) {
              final showFilters = _controller.loaded && !_controller.isEmpty;
              final visibleSelected = _selecting
                  ? _visibleSelectedIds()
                  : const <String>{};
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(
                    onSettings: _openSettings,
                    onLock: () => unawaited(_confirmLock()),
                  ),
                  Expanded(
                    child: wide && showFilters
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              FilterSidebar(controller: _controller),
                              Expanded(
                                child: _main(
                                  context,
                                  wide: true,
                                  visibleSelected: visibleSelected,
                                ),
                              ),
                            ],
                          )
                        : _main(
                            context,
                            wide: false,
                            visibleSelected: visibleSelected,
                          ),
                  ),
                  if (!keyboardOpen)
                    _selecting
                        ? _SelectionBar(
                            selectedCount: visibleSelected.length,
                            trashing: _trashing,
                            onTrash: () => unawaited(_confirmTrashSelected()),
                            onCancel: _exitSelection,
                          )
                        : _AddBar(
                            onAdd: _add,
                            onSelectTrash:
                                _controller.loaded &&
                                    _controller.results.isNotEmpty
                                ? _enterSelection
                                : null,
                          ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _main(
    BuildContext context, {
    required bool wide,
    required Set<String> visibleSelected,
  }) {
    final l10n = AppLocalizations.of(context);
    final c = _controller;
    if (!c.loaded) {
      if (c.loadFailed) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            l10n.somethingWrong,
            style: AppText.body.copyWith(color: AppColors.inkMuted),
          ),
        );
      }
      return const SizedBox.shrink();
    }
    if (c.isEmpty) return const _EmptyLibrary();

    final locale = Localizations.localeOf(context);
    final q = c.query;
    final chips = <Widget>[
      if (q.year != null)
        ActiveFilterChip(label: '${q.year}', onRemove: () => c.setYear(null)),
      if (q.year != null && q.month != null)
        ActiveFilterChip(
          label: formatMonthYear(locale, q.year!, q.month!),
          onRemove: () => c.setMonth(null),
        ),
      for (final s in q.sources)
        ActiveFilterChip(
          label: s.trim().isEmpty ? l10n.unnamedSource : s,
          onRemove: () => c.toggleSource(s),
        ),
    ];
    final n = c.results.length;
    final selectedCount = visibleSelected.length;
    final allVisibleSelected =
        n > 0 && c.results.every((d) => visibleSelected.contains(d.id));
    final basisText = c.basis == DateBasis.documentDate
        ? l10n.byDateOnDoc
        : l10n.byDateAdded;

    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The search, filters and counts keep their natural height; at very large
          // text they scroll inside 60% of the space so the cards always stay
          // reachable.
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: box.maxHeight * 0.6),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Builder(
                    builder: (context) {
                      final filters = _FiltersButton(
                        count: c.activeFilterCount,
                        onPressed: () {
                          _searchFocus.unfocus();
                          unawaited(showFilterSheet(context, c));
                        },
                      );
                      // The button shares the search row when the search box
                      // keeps at least 140 dp beside it; from about 1.6x text it
                      // goes back under the search box.
                      final beside =
                          !wide &&
                          box.maxWidth -
                                  40 -
                                  8 -
                                  _filtersButtonWidth(context) >=
                              140;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (beside)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: _SearchBox(
                                    controller: _search,
                                    focusNode: _searchFocus,
                                    onChanged: c.setText,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                filters,
                              ],
                            )
                          else
                            _SearchBox(
                              controller: _search,
                              focusNode: _searchFocus,
                              onChanged: c.setText,
                            ),
                          if (!beside && !wide || chips.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  if (!beside && !wide) ...[
                                    filters,
                                    if (chips.isNotEmpty)
                                      const SizedBox(width: 8),
                                  ],
                                  for (var i = 0; i < chips.length; i++) ...[
                                    if (i > 0) const SizedBox(width: 8),
                                    chips[i],
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  if (_selecting)
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          l10n.selectedCount(selectedCount),
                          style: AppText.bodyStrong,
                        ),
                        if (n > 0)
                          PlainTextButton(
                            label: allVisibleSelected
                                ? l10n.clearSelection
                                : l10n.selectAll,
                            fontSize: 16,
                            onPressed: _trashing
                                ? null
                                : (allVisibleSelected
                                      ? _clearSelection
                                      : _selectAllVisible),
                          ),
                      ],
                    )
                  else
                    Text(
                      '${l10n.docCount(n)} · $basisText',
                      style: AppText.caption,
                    ),
                  if (c.leftCount > 0) ...[
                    const SizedBox(height: 12),
                    _ProcessingBar(left: c.leftCount),
                  ],
                ],
              ),
            ),
          ),
          Expanded(
            child: n == 0
                ? _NoResults(onClear: _clearEverything)
                : _Grid(
                    controller: c,
                    wide: wide,
                    selecting: _selecting,
                    selectedIds: visibleSelected,
                    onOpen: _open,
                    onToggleSelect: _toggleSelect,
                    onLongPressDoc: _onLongPressDoc,
                    backupBanner: c.showBackupReminder
                        ? _BackupReminderBanner(
                            hasEverBackedUp: c.hasEverBackedUp,
                            onBackupNow: _openBackup,
                            onLater: c.dismissBackupReminder,
                          )
                        : null,
                  ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onSettings, required this.onLock});

  final VoidCallback onSettings;
  final VoidCallback onLock;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // The title alone on top; under it Settings at the left edge and Lock at
    // the right edge, both in the same borderless style (John, 2026-11-24).
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Semantics(
              header: true,
              child: Text(l10n.documentsTitle, style: AppText.screenTitle),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: _HeaderButton(
                  icon: Icons.tune_rounded,
                  label: l10n.settings,
                  onPressed: onSettings,
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: _HeaderButton(
                  icon: Icons.lock_outline_rounded,
                  label: l10n.lock,
                  onPressed: onLock,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      label: Text(label),
      style: TextButton.styleFrom(
        foregroundColor: AppColors.green,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        iconAlignment: IconAlignment.start,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: AppText.button.copyWith(fontSize: 16),
      ),
    );
  }
}

class _SearchBox extends StatelessWidget {
  const _SearchBox({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color, width: 1.5),
    );
    return TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onSubmitted: (_) => focusNode.unfocus(),
      onTapOutside: (_) => focusNode.unfocus(),
      textInputAction: TextInputAction.search,
      // The words typed here are about encrypted documents: the keyboard must
      // not learn them (it keeps its own unencrypted dictionary).
      enableIMEPersonalizedLearning: false,
      style: AppText.body.copyWith(fontSize: 17),
      decoration: InputDecoration(
        filled: true,
        fillColor: AppColors.surface,
        hintText: l10n.searchHint,
        hintMaxLines: 1,
        hintStyle: AppText.body.copyWith(
          fontSize: 17,
          color: AppColors.inkMuted,
          overflow: TextOverflow.ellipsis,
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          size: 22,
          color: AppColors.inkMuted,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        enabledBorder: border(AppColors.borderStrong),
        focusedBorder: border(AppColors.green),
        border: border(AppColors.borderStrong),
      ),
    );
  }
}

class _FiltersButton extends StatelessWidget {
  const _FiltersButton({required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FilledButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.tune_rounded, size: 18),
      label: Text(count == 0 ? l10n.filters : l10n.filtersCount(count)),
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.green,
        foregroundColor: AppColors.onGreen,
        minimumSize: const Size(48, 54),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: const StadiumBorder(),
        textStyle: AppText.button.copyWith(fontSize: 16),
      ),
    );
  }
}

class _ProcessingBar extends StatelessWidget {
  const _ProcessingBar({required this.left});

  final int left;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            const ExcludeSemantics(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: AppColors.green,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l10n.readingDocs(left),
                style: AppText.caption.copyWith(color: AppColors.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BackupReminderBanner extends StatelessWidget {
  const _BackupReminderBanner({
    required this.hasEverBackedUp,
    required this.onBackupNow,
    required this.onLater,
  });

  final bool hasEverBackedUp;
  final VoidCallback onBackupNow;
  final VoidCallback onLater;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.warnBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1, right: 8),
                  child: ExcludeSemantics(
                    child: Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: AppColors.warnInk,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    hasEverBackedUp
                        ? l10n.backupReminderOverdue
                        : l10n.backupReminderTitle,
                    style: AppText.bodyStrong.copyWith(
                      color: AppColors.warnInk,
                      fontSize: 15,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 0,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                PlainTextButton(
                  label: l10n.backupNow,
                  color: AppColors.greenDark,
                  fontSize: 15,
                  onPressed: onBackupNow,
                ),
                PlainTextButton(
                  label: l10n.backupLater,
                  color: AppColors.warnInk,
                  fontSize: 15,
                  onPressed: onLater,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({
    required this.controller,
    required this.wide,
    required this.selecting,
    required this.selectedIds,
    required this.onOpen,
    required this.onToggleSelect,
    required this.onLongPressDoc,
    this.backupBanner,
  });

  final LibraryController controller;
  final bool wide;
  final bool selecting;
  final Set<String> selectedIds;
  final Future<void> Function(KeeperDocument) onOpen;
  final ValueChanged<String> onToggleSelect;
  final ValueChanged<String> onLongPressDoc;
  final Widget? backupBanner;

  @override
  Widget build(BuildContext context) {
    final docs = controller.results;
    final bannerOffset = backupBanner == null ? 0 : 1;
    return LayoutBuilder(
      builder: (context, box) {
        // Two columns on a phone; more on wide screens (about 190 dp each).
        final columns = wide
            ? ((box.maxWidth - 40 + 12) / 190).floor().clamp(2, 8)
            : 2;
        final rows = (docs.length + columns - 1) ~/ columns;
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          itemCount: rows + bannerOffset,
          itemBuilder: (context, index) {
            if (bannerOffset == 1 && index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: backupBanner,
              );
            }
            final row = index - bannerOffset;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var col = 0; col < columns; col++) ...[
                      if (col > 0) const SizedBox(width: 12),
                      Expanded(
                        child: row * columns + col < docs.length
                            ? _card(docs[row * columns + col])
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _card(KeeperDocument d) => DocCard(
    key: ValueKey(d.id),
    doc: d,
    basis: controller.basis,
    peekThumbnail: controller.peekThumbnail,
    loadThumbnail: controller.loadThumbnail,
    selecting: selecting,
    selected: selectedIds.contains(d.id),
    onTap: selecting
        ? () => onToggleSelect(d.id)
        : () => unawaited(onOpen(d)),
    onLongPress: selecting ? null : () => onLongPressDoc(d.id),
  );
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.emptyTitle,
              style: AppText.section,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.emptyBody,
              style: AppText.body.copyWith(color: AppColors.inkMuted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults({required this.onClear});

  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.nothingMatches,
              style: AppText.section,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            PlainTextButton(label: l10n.clearFilters, onPressed: onClear),
          ],
        ),
      ),
    );
  }
}

class _BottomBarFrame extends StatelessWidget {
  const _BottomBarFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.paper,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
        child: child,
      ),
    );
  }
}

class _AddBar extends StatelessWidget {
  const _AddBar({required this.onAdd, this.onSelectTrash});

  final VoidCallback onAdd;
  final VoidCallback? onSelectTrash;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _BottomBarFrame(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: PrimaryButton(
              label: l10n.addDocument,
              icon: Icons.add_rounded,
              height: 54,
              fontSize: onSelectTrash != null ? 15.5 : null,
              iconSize: onSelectTrash != null ? 20 : 22,
              onPressed: onAdd,
            ),
          ),
          if (onSelectTrash != null) ...[
            const SizedBox(width: 8),
            _CompactTrashButton(
              label: l10n.trash,
              onPressed: onSelectTrash!,
            ),
          ],
        ],
      ),
    );
  }
}

/// Compact outlined trash button placed beside "Add document" to enter
/// multi-select mode without crowding the primary action.
class _CompactTrashButton extends StatelessWidget {
  const _CompactTrashButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 56, maxWidth: 74),
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.danger,
          minimumSize: const Size(56, 54),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          side: const BorderSide(color: AppColors.danger, width: 1.5),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const ExcludeSemantics(child: Icon(Icons.delete_outline, size: 19)),
            const SizedBox(height: 1),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: AppText.small.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.danger,
                  height: 1.1,
                ),
                maxLines: 1,
                softWrap: false,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.selectedCount,
    required this.trashing,
    required this.onTrash,
    required this.onCancel,
  });

  final int selectedCount;
  final bool trashing;
  final VoidCallback onTrash;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _BottomBarFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DangerButton(
            label: l10n.moveToTrashCount(selectedCount),
            onPressed: (selectedCount == 0 || trashing) ? null : onTrash,
          ),
          const SizedBox(height: 4),
          Center(
            child: PlainTextButton(
              label: l10n.cancel,
              onPressed: trashing ? null : onCancel,
            ),
          ),
        ],
      ),
    );
  }
}

/// Width of the Filters button at the current text size, measured with the
/// longest label ("Filters · 99") so the layout does not jump when the count
/// changes: label + 18 icon + 8 gap + 32 padding + 2 spare.
double _filtersButtonWidth(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  final painter = TextPainter(
    text: TextSpan(
      text: l10n.filtersCount(99),
      style: AppText.button.copyWith(fontSize: 16),
    ),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final w = painter.width + 18 + 8 + 32 + 2;
  painter.dispose();
  return w;
}

import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../ai/processing_queue.dart';
import '../../domain/document_repository.dart';
import '../../domain/models.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../capture/camera_port.dart';
import '../capture/capture_flow.dart';
import '../common/app_dialog.dart';
import '../common/back_button_labeled.dart';
import '../common/plain_text_button.dart';
import '../common/secondary_button.dart';
import '../import/add_document_sheet.dart';
import '../import/file_picker_port.dart';
import '../import/import_screen.dart';
import '../library/thumbnail_cache.dart';
import '../unlock/session_controller.dart';
import '../unlock/unlocked_services.dart';
import 'mini_thumbnail.dart';
import 'page_pictures.dart';

/// Reorder, remove and add the pages of one photo document (Task 18 rulings
/// 29-32). Every change is saved at once; the document view reads the
/// document again when this screen closes.
///
/// A move names both the position and the original blob id the screen shows;
/// if the stored order differs, nothing moves (ruling 30). Remove finds its
/// page by blob id.
class PagesScreen extends StatefulWidget {
  const PagesScreen({
    super.key,
    required this.session,
    required this.documentId,
    required this.picker,
    required this.cameraFactory,
  });

  final SessionController session;
  final String documentId;
  final FilePickerPort picker;
  final CameraPortFactory cameraFactory;

  @override
  State<PagesScreen> createState() => _PagesScreenState();
}

class _PagesScreenState extends State<PagesScreen> {
  UnlockedServices? _services;
  final ThumbnailCache _thumbs = ThumbnailCache(capacity: 50);
  StreamSubscription<QueueStatus>? _statusSub;
  QueueStatus _status = const QueueStatus(0, null);
  Timer? _reloadTimer;

  KeeperDocument? _doc;
  bool _busy = false;
  bool _leaving = false;
  int _loadSeq = 0;

  /// After every await: the same unlocked session, and this screen still here.
  bool get _alive {
    final s = widget.session;
    return mounted && s.isUnlocked && identical(s.services, _services);
  }

  @override
  void initState() {
    super.initState();
    final services = widget.session.services;
    if (services == null || widget.session.vault == null) {
      _leaving = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
      return;
    }
    _services = services;
    widget.session.addListener(_onSession);
    _status = services.queue.currentStatus;
    _statusSub = services.queue.status.listen(_onStatus);
    unawaited(_load());
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSession);
    _statusSub?.cancel();
    _reloadTimer?.cancel();
    _thumbs.clear();
    super.dispose();
  }

  // A lock pops this screen (app.dart); if something else keeps it for a
  // moment, nothing decrypted stays on it.
  void _onSession() {
    if (_alive || !mounted) return;
    _thumbs.clear();
    setState(() => _doc = null);
  }

  // New pages get their pictures from the processing queue: read the document
  // again a moment after a job for it ends.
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

  /// The document is not there (or cannot have its pages changed): say so and
  /// go back.
  void _gone() {
    if (_leaving || !mounted) return;
    _leaving = true;
    _say(AppLocalizations.of(context).documentGone);
    Navigator.of(context).maybePop();
  }

  Future<Uint8List?> _readThumb(String blobId) async {
    final vault = widget.session.vault;
    final services = _services;
    if (vault == null || services == null || !_alive) return null;
    final bytes = await vault.blobs.get(blobId);
    return _alive ? bytes : null;
  }

  Future<void> _load() async {
    final services = _services;
    if (services == null || _leaving) return;
    final seq = ++_loadSeq;
    try {
      final d = await services.docs.get(widget.documentId);
      if (!_alive || seq != _loadSeq) return;
      if (d.isTrashed || documentKind(d) != DocumentKind.images) {
        _gone();
        return;
      }
      setState(() => _doc = d);
    } on StateError {
      if (_alive) _gone();
    } catch (e) {
      debugPrint('Reading the pages failed (${e.runtimeType})');
      if (mounted && _alive && _doc == null) {
        _say(AppLocalizations.of(context).somethingWrong);
      }
    }
  }

  /// One change at a time: the buttons are off while a change is being made.
  Future<void> _guarded(Future<void> Function() change) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await change();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---- Changes ------------------------------------------------------------

  // Ruling 30: the page must still be at [from] with [blobId]; if the stored
  // order differs from what this screen shows, nothing moves.
  Future<void> _move(int from, String blobId, int by) => _guarded(() async {
    final services = _services!;
    try {
      final saved = await services.docs.update(widget.documentId, (d) {
        if (from < 0 || from >= d.pages.length) return;
        if (d.pages[from].originalBlobId != blobId) return;
        final to = from + by;
        if (from < 0 || to < 0 || to >= d.pages.length) return;
        d.pages.insert(to, d.pages.removeAt(from));
      });
      if (!_alive) return;
      if (saved == null || saved.isTrashed) {
        _gone();
        return;
      }
      _loadSeq++;
      setState(() => _doc = saved);
    } catch (e) {
      debugPrint('Moving a page failed (${e.runtimeType})');
      if (mounted && _alive) _say(AppLocalizations.of(context).somethingWrong);
    }
  });

  Future<void> _remove(int number, DocPage page) async {
    final l10n = AppLocalizations.of(context);
    final yes = await showConfirmDialog(
      context,
      icon: Icons.delete_outline,
      iconColor: AppColors.danger,
      title: l10n.removePageTitle(number),
      body: l10n.removePageBody,
      confirmLabel: l10n.removePage,
      danger: true,
    );
    if (!yes || !_alive) return;
    await _guarded(() async {
      try {
        await _services!.docs.removePage(
          widget.documentId,
          page.originalBlobId,
        );
      } on LastPageException {
        // The button is hidden for the last page; this is another writer's doing.
        if (_alive) _say(l10n.somethingWrong);
      } on ArgumentError {
        // The page was already gone: the list below shows what is left.
      } on StateError {
        if (_alive) _gone();
        return;
      } catch (e) {
        debugPrint('Removing a page failed (${e.runtimeType})');
        if (_alive) _say(l10n.somethingWrong);
      }
      if (_alive) await _load();
    });
  }

  Future<void> _add() async {
    final l10n = AppLocalizations.of(context);
    final choice = await showAddDocumentSheet(context, title: l10n.addPage);
    if (choice == null || !mounted || !_alive) return;
    final navigator = Navigator.of(context);
    switch (choice) {
      case AddDocumentChoice.takePhoto:
        await navigator.push<String>(
          MaterialPageRoute<String>(
            builder: (_) => CaptureFlowScreen(
              session: widget.session,
              cameraFactory: widget.cameraFactory,
              appendToDocumentId: widget.documentId,
            ),
          ),
        );
      case AddDocumentChoice.fromPhone:
        await navigator.push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ImportScreen(
              session: widget.session,
              picker: widget.picker,
              appendToDocumentId: widget.documentId,
            ),
          ),
        );
    }
    if (_alive) await _load();
  }

  // ---- Build --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final d = _doc;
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
                          l10n.pagesTitle,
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < d.pages.length; i++) ...[
                            _PageCard(
                              key: ValueKey('page-card-$i'),
                              number: i + 1,
                              page: d.pages[i],
                              cache: _thumbs,
                              read: _readThumb,
                              canMoveUp: i > 0,
                              canMoveDown: i < d.pages.length - 1,
                              canRemove: d.pages.length > 1,
                              busy: _busy,
                              onUp: () => _move(i, d.pages[i].originalBlobId, -1),
                              onDown: () => _move(i, d.pages[i].originalBlobId, 1),
                              onRemove: () => _remove(i + 1, d.pages[i]),
                            ),
                            const SizedBox(height: 10),
                          ],
                          const SizedBox(height: 4),
                          SecondaryButton(
                            label: l10n.addPage,
                            icon: Icons.add_a_photo_outlined,
                            onPressed: _busy ? null : _add,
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

/// One page: its picture, its number and the buttons that change it.
class _PageCard extends StatelessWidget {
  const _PageCard({
    super.key,
    required this.number,
    required this.page,
    required this.cache,
    required this.read,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.canRemove,
    required this.busy,
    required this.onUp,
    required this.onDown,
    required this.onRemove,
  });

  final int number;
  final DocPage page;
  final ThumbnailCache cache;
  final Future<Uint8List?> Function(String blobId) read;
  final bool canMoveUp;
  final bool canMoveDown;
  final bool canRemove;
  final bool busy;
  final VoidCallback onUp;
  final VoidCallback onDown;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final name = l10n.pageN(number);

    // Each button says which page it is for when read out ("Move up, Page 2").
    Widget button(
      String label,
      VoidCallback onTap, {
      IconData? icon,
      Color color = AppColors.green,
    }) {
      return Semantics(
        button: true,
        excludeSemantics: true,
        enabled: !busy,
        label: '$label, $name',
        onTap: busy ? null : onTap,
        child: PlainTextButton(
          label: label,
          icon: icon,
          color: color,
          fontSize: 16,
          onPressed: busy ? null : onTap,
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              MiniThumbnail(blobId: page.thumbBlobId, cache: cache, read: read),
              const SizedBox(width: 12),
              Expanded(child: Text(name, style: AppText.bodyStrong)),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (canMoveUp)
                button(l10n.moveUp, onUp, icon: Icons.arrow_upward_rounded),
              if (canMoveDown)
                button(
                  l10n.moveDown,
                  onDown,
                  icon: Icons.arrow_downward_rounded,
                ),
              if (canRemove)
                button(
                  l10n.removePage,
                  onRemove,
                  icon: Icons.delete_outline,
                  color: AppColors.danger,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

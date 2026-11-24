import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../domain/document_repository.dart';
import '../../domain/models.dart';
import '../../domain/settings_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/app_dialog.dart';
import '../common/back_button_labeled.dart';
import '../common/danger_button.dart';
import '../common/info_box.dart';
import '../common/secondary_button.dart';
import '../library/library_format.dart';
import '../library/thumbnail_cache.dart';
import '../unlock/session_controller.dart';
import '../unlock/unlocked_services.dart';
import 'mini_thumbnail.dart';

/// The trash (handoff 8.2, Task 18 rulings 33-34): trashed documents, newest
/// first, with the days left before they are deleted. "Bring back" returns a
/// document to the library; "Delete forever" asks first and then removes the
/// record and every blob of it. A trashed document cannot be opened.
///
/// "Now" is the session clock, the same one the unlock-time purge uses.
class TrashScreen extends StatefulWidget {
  const TrashScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  UnlockedServices? _services;
  final ThumbnailCache _thumbs = ThumbnailCache(capacity: 50);

  List<KeeperDocument>? _docs;
  DateBasis _basis = DateBasis.documentDate;
  bool _busy = false;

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
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
      return;
    }
    _services = services;
    widget.session.addListener(_onSession);
    unawaited(_load());
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSession);
    _thumbs.clear();
    super.dispose();
  }

  // A lock pops this screen (app.dart); if something else keeps it for a
  // moment, nothing decrypted stays on it.
  void _onSession() {
    if (_alive || !mounted) return;
    _thumbs.clear();
    setState(() => _docs = null);
  }

  void _say(String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<Uint8List?> _readThumb(String blobId) async {
    final vault = widget.session.vault;
    if (vault == null || !_alive) return null;
    final bytes = await vault.blobs.get(blobId);
    return _alive ? bytes : null;
  }

  Future<void> _load() async {
    final services = _services;
    final vault = widget.session.vault;
    if (services == null || vault == null) return;
    try {
      var basis = _basis;
      try {
        basis = (await SettingsRepository(vault).load()).dateBasis;
      } catch (e) {
        debugPrint('Reading the date setting failed (${e.runtimeType})');
      }
      final all = await services.docs.loadAll();
      if (!_alive) return;
      final trashed = [
        for (final d in all)
          if (d.isTrashed) d,
      ]..sort((a, b) => b.deletedAtMs!.compareTo(a.deletedAtMs!));
      setState(() {
        _basis = basis;
        _docs = trashed;
      });
    } catch (e) {
      debugPrint('Reading the trash failed (${e.runtimeType})');
      if (mounted && _alive && _docs == null) {
        _say(AppLocalizations.of(context).somethingWrong);
      }
    }
  }

  Future<void> _guarded(Future<void> Function() change) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await change();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _bringBack(KeeperDocument d) => _guarded(() async {
    final l10n = AppLocalizations.of(context);
    try {
      await _services!.docs.restore(d.id);
      if (_alive) _say(l10n.broughtBack);
    } on StateError {
      // Deleted meanwhile (for example by the unlock-time purge): not there.
      if (_alive) _say(l10n.documentGone);
    } catch (e) {
      debugPrint('Bringing a document back failed (${e.runtimeType})');
      if (_alive) _say(l10n.somethingWrong);
    }
    if (_alive) await _load();
  });

  Future<void> _deleteForever(KeeperDocument d) async {
    final l10n = AppLocalizations.of(context);
    final yes = await showConfirmDialog(
      context,
      icon: Icons.delete_outline,
      iconColor: AppColors.danger,
      title: l10n.deleteForeverTitle,
      body: l10n.deleteForeverBody,
      confirmLabel: l10n.deleteForever,
      danger: true,
    );
    if (!yes || !_alive) return;
    await _guarded(() async {
      try {
        await _services!.docs.deleteForever(d.id);
      } on StateError {
        // Already gone, or brought back by another screen: nothing is deleted.
        if (_alive) _say(l10n.documentGone);
      } catch (e) {
        debugPrint('Deleting a document failed (${e.runtimeType})');
        if (_alive) _say(l10n.somethingWrong);
      }
      if (_alive) await _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final docs = _docs;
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
                          l10n.trash,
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
              child: docs == null
                  ? const SizedBox.shrink()
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          InfoBox(child: Text(l10n.trashNote)),
                          const SizedBox(height: 14),
                          if (docs.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 24),
                              child: Text(
                                l10n.trashEmpty,
                                style: AppText.body,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          for (final d in docs) ...[
                            _TrashCard(
                              key: ValueKey('trash-card-${d.id}'),
                              doc: d,
                              basis: _basis,
                              nowMs: widget.session.nowMs(),
                              cache: _thumbs,
                              read: _readThumb,
                              busy: _busy,
                              onBringBack: () => _bringBack(d),
                              onDeleteForever: () => _deleteForever(d),
                            ),
                            const SizedBox(height: 10),
                          ],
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

/// One trashed document: picture, name, date, days left, and the two actions.
class _TrashCard extends StatelessWidget {
  const _TrashCard({
    super.key,
    required this.doc,
    required this.basis,
    required this.nowMs,
    required this.cache,
    required this.read,
    required this.busy,
    required this.onBringBack,
    required this.onDeleteForever,
  });

  final KeeperDocument doc;
  final DateBasis basis;
  final int nowMs;
  final ThumbnailCache cache;
  final Future<Uint8List?> Function(String blobId) read;
  final bool busy;
  final VoidCallback onBringBack;
  final VoidCallback onDeleteForever;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final name = doc.source.trim().isEmpty ? l10n.unnamedSource : doc.source;
    final left = trashDaysLeft(doc.deletedAtMs!, nowMs);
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MiniThumbnail(
                blobId: doc.pages.isEmpty ? null : doc.pages.first.thumbBlobId,
                cache: cache,
                read: read,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: AppText.cardTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(cardDate(locale, doc, basis), style: AppText.caption),
                    const SizedBox(height: 4),
                    left > 0
                        ? Text(
                            l10n.daysLeft(left),
                            style: AppText.caption.copyWith(
                              color: AppColors.inkMuted,
                            ),
                          )
                        : Text(
                            l10n.trashDueNow,
                            style: AppText.caption.copyWith(
                              color: AppColors.warnInk,
                            ),
                          ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SecondaryButton(
            label: l10n.bringBack,
            height: 48,
            onPressed: busy ? null : onBringBack,
          ),
          const SizedBox(height: 10),
          DangerButton(
            label: l10n.deleteForever,
            height: 48,
            onPressed: busy ? null : onDeleteForever,
          ),
        ],
      ),
    );
  }
}

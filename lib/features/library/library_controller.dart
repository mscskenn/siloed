import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../ai/processing_queue.dart';
import '../../domain/library_index.dart';
import '../../domain/models.dart';
import '../../domain/settings_repository.dart';
import '../backup/backup_service.dart' show backupReminderDue;
import '../unlock/session_controller.dart';
import '../unlock/unlocked_services.dart';
import 'thumbnail_cache.dart';

/// What the library screen shows: the documents that match the search words,
/// the year, the month and the places the person chose, with the counts for
/// the filters. Owns the in-memory thumbnails.
///
/// [LibraryIndex] is a snapshot, so every change to the document set builds
/// a new one ([reload]). A reload that is still running when the app locks is
/// dropped; after a lock nothing is read from the vault.
class LibraryController extends ChangeNotifier {
  LibraryController({
    required this.session,
    ThumbnailCache? thumbnails,
    this.reloadDelay = const Duration(milliseconds: 300),
  }) : thumbnails = thumbnails ?? ThumbnailCache() {
    _services = session.services;
    session.addListener(_onSession);
    final queue = _services?.queue;
    if (queue != null) {
      _status = queue.currentStatus;
      _busy = _busyOf(_status);
      _statusSub = queue.status.listen(_onStatus);
    }
  }

  final SessionController session;
  final ThumbnailCache thumbnails;

  /// How long to wait after a queue event before reading the documents again.
  final Duration reloadDelay;

  UnlockedServices? _services;
  StreamSubscription<QueueStatus>? _statusSub;
  Timer? _reloadTimer;
  bool _disposed = false;
  int _reloadSeq = 0;

  LibraryIndex? _index;
  List<KeeperDocument>? _docs;
  Map<String, String> _categoryLabels = const {};
  DateBasis _basis = DateBasis.documentDate;
  int? _lastBackupMs;
  bool _backupBannerDismissed = false;
  LibraryQuery _query = LibraryQuery();
  List<KeeperDocument> _results = const [];
  bool _loaded = false;
  bool _loadFailed = false;
  QueueStatus _status = const QueueStatus(0, null);
  int _busy = 0;

  LibraryQuery get query => _query;
  List<KeeperDocument> get results => _results;

  /// The snapshot the results and counts come from; null until the first load.
  LibraryIndex? get index => _index;
  DateBasis get basis => _basis;

  /// True once the documents were read at least once.
  bool get loaded => _loaded;

  /// True when the documents could not be read and nothing was shown yet.
  bool get loadFailed => _loadFailed && !_loaded;

  /// True when the library has no document at all (not only no match).
  bool get isEmpty => _loaded && _index!.search(LibraryQuery()).isEmpty;

  /// True when a backup has ever been created.
  bool get hasEverBackedUp => _lastBackupMs != null;

  /// True when the library should show the monthly backup reminder banner:
  /// loaded, at least one document exists, not dismissed for this session, and
  /// never backed up or >= 30 days since the last backup.
  bool get showBackupReminder =>
      _loaded &&
      !isEmpty &&
      !_backupBannerDismissed &&
      backupReminderDue(_lastBackupMs, session.nowMs());

  /// Hides the backup reminder banner until the next unlock.
  void dismissBackupReminder() {
    if (_backupBannerDismissed) return;
    _backupBannerDismissed = true;
    notifyListeners();
  }

  /// Documents still to read in the background: the waiting ones plus the one
  /// being read.
  int get leftCount => _busyOf(_status);

  /// Year, month and places chosen (the search words are not counted).
  int get activeFilterCount =>
      (_query.year != null ? 1 : 0) +
      (_query.month != null ? 1 : 0) +
      _query.sources.length;

  bool get hasAnyFilter =>
      activeFilterCount > 0 || _query.text.trim().isNotEmpty;

  // ---- Counts for the filters (ruling 2) ---------------------------------

  Map<int, int> get yearCounts => _index?.yearCountsFor(_query) ?? const {};
  Map<int, int> get monthCounts => _index?.monthCountsFor(_query) ?? const {};
  Map<String, int> get sourceCounts =>
      _index?.sourceCountsFor(_query) ?? const {};

  // ---- Changing the query ------------------------------------------------

  void _set(LibraryQuery q) {
    _query = q;
    _results = _index?.search(q) ?? const [];
    notifyListeners();
  }

  /// A new year clears the month. Null clears both.
  void setYear(int? y) {
    if (y == _query.year) return;
    _set(LibraryQuery(year: y, sources: _query.sources, text: _query.text));
  }

  /// Selects [y]; selecting the chosen year again clears it (and its month).
  void toggleYear(int y) => setYear(y == _query.year ? null : y);

  /// Needs a chosen year; ignored without one.
  void setMonth(int? m) {
    if (_query.year == null || m == _query.month) return;
    _set(
      LibraryQuery(
        year: _query.year,
        month: m,
        sources: _query.sources,
        text: _query.text,
      ),
    );
  }

  void toggleMonth(int m) => setMonth(m == _query.month ? null : m);

  /// Adds [s] to the chosen places, or removes it when it is chosen.
  void toggleSource(String s) {
    final next = {..._query.sources};
    if (!next.remove(s)) next.add(s);
    _set(
      LibraryQuery(
        year: _query.year,
        month: _query.month,
        sources: next,
        text: _query.text,
      ),
    );
  }

  void clearSources() {
    if (_query.sources.isEmpty) return;
    _set(
      LibraryQuery(year: _query.year, month: _query.month, text: _query.text),
    );
  }

  void setText(String t) {
    if (t == _query.text) return;
    _set(
      LibraryQuery(
        year: _query.year,
        month: _query.month,
        sources: _query.sources,
        text: t,
      ),
    );
  }

  /// "Clear all" of the filters sheet: year, month and places (not the words).
  void clearFilters() {
    if (activeFilterCount == 0) return;
    _set(LibraryQuery(text: _query.text));
  }

  /// "Clear filters" of the empty result: filters and search words.
  void clearEverything() {
    if (!hasAnyFilter) return;
    _set(LibraryQuery());
  }

  // ---- Reading the documents ---------------------------------------------

  bool _alive(UnlockedServices services) =>
      !_disposed && session.isUnlocked && identical(session.services, services);

  /// The display names of the built-in categories in the active language, so
  /// the search finds "Resibo" as well as "receipt". Keeps the map and, when
  /// the documents are loaded, builds the index and the results again WITHOUT
  /// notifying (it is called from `didChangeDependencies`; the screen is
  /// rebuilt anyway).
  set categoryLabels(Map<String, String> labels) {
    _categoryLabels = labels;
    final docs = _docs;
    if (docs == null) return;
    _index = LibraryIndex(docs, _basis, categoryLabels: labels);
    _results = _index!.search(_query);
  }

  /// Reads the documents and the settings again and builds a new index. The
  /// query stays. Does nothing after a lock.
  Future<void> reload() async {
    final services = _services;
    if (services == null || !_alive(services)) return;
    final seq = ++_reloadSeq;
    try {
      final docs = await services.docs.loadAll();
      if (!_alive(services) || seq != _reloadSeq) return;
      final vault = session.vault;
      if (vault == null) return;
      final settings = await SettingsRepository(vault).load();
      if (!_alive(services) || seq != _reloadSeq) return;
      _basis = settings.dateBasis;
      _lastBackupMs = settings.lastBackupMs;
      _docs = docs;
      _index = LibraryIndex(docs, _basis, categoryLabels: _categoryLabels);
      _results = _index!.search(_query);
      _loaded = true;
      _loadFailed = false;
    } catch (e) {
      debugPrint('Reading the library failed (${e.runtimeType})');
      if (!_alive(services) || seq != _reloadSeq) return;
      _loadFailed = true;
    }
    notifyListeners();
  }

  void _reloadSoon() {
    _reloadTimer?.cancel();
    _reloadTimer = Timer(reloadDelay, () => unawaited(reload()));
  }

  static int _busyOf(QueueStatus s) =>
      s.pending + (s.currentDocumentId != null ? 1 : 0);

  void _onStatus(QueueStatus next) {
    final before = _status;
    final busyBefore = _busy;
    _status = next;
    _busy = _busyOf(next);
    // A job ended: the one that was running is gone or another one runs now,
    // or there is less to do than before. Then a thumbnail or the text of a
    // document has probably changed.
    final jobEnded =
        before.currentDocumentId != null &&
        (next.currentDocumentId != before.currentDocumentId ||
            _busy < busyBefore);
    if (jobEnded) _reloadSoon();
    notifyListeners();
  }

  void _onSession() {
    if (!session.isUnlocked || !identical(session.services, _services)) {
      // Locked: no decrypted picture may stay in memory.
      thumbnails.clear();
      _reloadTimer?.cancel();
      _reloadSeq++;
    }
  }

  // ---- Thumbnails ---------------------------------------------------------

  /// The cached thumbnail of [blobId], or null (also marks it as just used).
  Uint8List? peekThumbnail(String blobId) => thumbnails.peek(blobId);

  /// Decrypts a thumbnail in memory (lazily, when a card needs it). Null after
  /// a lock or when it cannot be read.
  Future<Uint8List?> loadThumbnail(String blobId) {
    return thumbnails.get(blobId, () async {
      final services = _services;
      final vault = session.vault;
      if (services == null || vault == null || !_alive(services)) return null;
      final bytes = await vault.blobs.get(blobId);
      return _alive(services) ? bytes : null;
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _reloadTimer?.cancel();
    unawaited(_statusSub?.cancel());
    session.removeListener(_onSession);
    thumbnails.clear();
    super.dispose();
  }
}

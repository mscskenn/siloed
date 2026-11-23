import 'dart:collection';
import 'dart:typed_data';

/// In-memory cache of decrypted list thumbnails, least recently used first
/// out. Nothing here is ever written to disk. [clear] drops every entry (the
/// screen calls it when the app locks).
///
/// A load that was started before [clear] and finishes after it is not stored,
/// so a lock cannot leave a decrypted picture behind.
class ThumbnailCache {
  ThumbnailCache({this.capacity = 200}) : assert(capacity > 0);

  final int capacity;

  // Insertion order = use order: the first key is the least recently used.
  final LinkedHashMap<String, Uint8List> _entries =
      LinkedHashMap<String, Uint8List>();
  final Map<String, Future<Uint8List?>> _loading = {};
  int _generation = 0;

  int get length => _entries.length;

  bool contains(String blobId) => _entries.containsKey(blobId);

  /// The cached bytes (and marks them as just used), or null.
  Uint8List? peek(String blobId) {
    final bytes = _entries.remove(blobId);
    if (bytes != null) _entries[blobId] = bytes;
    return bytes;
  }

  /// The bytes of [blobId]: from the cache, or from [load] (once, even when
  /// several cards ask at the same time). Null when [load] returns null or
  /// throws; a failure is not cached, so the next ask tries again.
  Future<Uint8List?> get(String blobId, Future<Uint8List?> Function() load) {
    final cached = peek(blobId);
    if (cached != null) return Future<Uint8List?>.value(cached);
    final running = _loading[blobId];
    if (running != null) return running;
    final generation = _generation;
    final future = () async {
      try {
        final bytes = await load();
        if (bytes != null && generation == _generation) _put(blobId, bytes);
        return generation == _generation ? bytes : null;
      } catch (_) {
        return null;
      } finally {
        if (generation == _generation) _loading.remove(blobId);
      }
    }();
    _loading[blobId] = future;
    return future;
  }

  void _put(String blobId, Uint8List bytes) {
    _entries.remove(blobId);
    _entries[blobId] = bytes;
    while (_entries.length > capacity) {
      _entries.remove(_entries.keys.first);
    }
  }

  /// Drops every entry and forgets running loads' results.
  void clear() {
    _generation++;
    _entries.clear();
    _loading.clear();
  }
}

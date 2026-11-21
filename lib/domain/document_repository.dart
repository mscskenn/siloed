import '../core/vault/vault.dart';
import 'models.dart';

const int _dayMs = 86400000;

/// Trashed documents stay this long before they are purged.
const int trashRetentionMs = 30 * _dayMs;

/// Tombstones are removed once they are this old.
const int tombstoneRetentionMs = 90 * _dayMs;

/// Documents on top of the vault. Record kind `doc`, record id = document id.
class DocumentRepository {
  static const String kind = 'doc';

  final Vault _vault;
  final int Function() _now;

  DocumentRepository(Vault vault, {int Function()? nowMs})
      : _vault = vault,
        _now = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  /// Every document that is not a tombstone, trashed ones included (callers
  /// filter with [KeeperDocument.isTrashed]). Blobs are not opened. A corrupt
  /// record or a malformed body throws; nothing is skipped.
  Future<List<KeeperDocument>> loadAll() async {
    final out = <KeeperDocument>[];
    for (final r in await _vault.records.all()) {
      if (r.kind != kind || r.deletedAtMs != null) continue;
      out.add(_fromRecord(r));
    }
    return out;
  }

  KeeperDocument _fromRecord(VaultRecord r) {
    final d = KeeperDocument.fromJson(r.body);
    if (d.id != r.id) {
      throw const FormatException('Document id does not match its record');
    }
    return d;
  }

  /// Writes the document record. Callers put all blobs first and save the
  /// document last, so a record never points at a blob that is not there yet.
  /// Throws [ArgumentError] for a document without pages.
  Future<void> save(KeeperDocument d) async {
    if (d.pages.isEmpty) {
      throw ArgumentError('A document needs at least one page');
    }
    // Reject anything that load would reject, so one bad save can never make
    // the whole library unreadable. Throws FormatException, writes nothing.
    final body = d.toJson();
    KeeperDocument.fromJson(body);
    await _vault.records.put(VaultRecord(
      id: d.id,
      kind: kind,
      deviceId: _vault.deviceId,
      updatedAtMs: _now(),
      body: body,
    ));
  }

  Future<KeeperDocument> _get(String id) async {
    final r = await _vault.records.get(id);
    if (r == null || r.kind != kind || r.deletedAtMs != null) {
      throw StateError('No such document');
    }
    return _fromRecord(r);
  }

  /// Sets [KeeperDocument.deletedAtMs]; an already trashed document keeps its
  /// first time. Unknown id: [StateError].
  Future<void> moveToTrash(String id) async {
    final d = await _get(id);
    if (d.isTrashed) return;
    d.deletedAtMs = _now();
    await save(d);
  }

  /// Clears [KeeperDocument.deletedAtMs]. Unknown id: [StateError].
  Future<void> restore(String id) async {
    final d = await _get(id);
    d.deletedAtMs = null;
    await save(d);
  }

  /// For documents trashed 30 days ago or more: replaces the record with a
  /// tombstone first, then deletes the blobs. A crash in between leaves only
  /// orphan blobs (cleaned later by `Vault.deleteOrphanBlobs`), never a
  /// document pointing at missing blobs. Returns how many were purged.
  Future<int> purgeTrash({required int nowMs}) async {
    var n = 0;
    for (final d in await loadAll()) {
      final t = d.deletedAtMs;
      if (t == null || nowMs - t < trashRetentionMs) continue;
      await _vault.records
          .tombstone(d.id, nowMs: nowMs, deviceId: _vault.deviceId);
      for (final blobId in referencedBlobIds(d)) {
        await _vault.blobs.delete(blobId);
      }
      n++;
    }
    return n;
  }

  /// Removes tombstones that are 90 days old. Returns how many.
  Future<int> purgeOldTombstones({required int nowMs}) =>
      _vault.records.purgeTombstonesBefore(nowMs - tombstoneRetentionMs);
}

import 'dart:io';

import 'package:cryptography/cryptography.dart';

import 'blob_store.dart';
import 'record_store.dart';

export 'blob_store.dart';
export 'record_store.dart';

/// The opened vault: encrypted blobs and records under a root directory.
class Vault {
  final String deviceId;
  final BlobStore blobs;
  final RecordStore records;

  Vault._(this.deviceId, this.blobs, this.records);

  /// Creates `blobs/` and `records/` if missing and removes leftover `.tmp`
  /// files there (encrypted fragments of a write that was killed).
  static Vault open(Directory root, SecretKey dataKey,
      {required String deviceId}) {
    final sep = Platform.pathSeparator;
    final blobsDir = Directory('${root.path}${sep}blobs')
      ..createSync(recursive: true);
    final recordsDir = Directory('${root.path}${sep}records')
      ..createSync(recursive: true);
    for (final d in [blobsDir, recordsDir]) {
      for (final e in d.listSync(followLinks: false)) {
        if (e is File && e.path.endsWith('.tmp')) e.deleteSync();
      }
    }
    return Vault._(deviceId, BlobStore(blobsDir, dataKey),
        RecordStore(recordsDir, dataKey));
  }

  /// Deletes blobs not in [referencedIds] that are older than [minAge] (newer
  /// ones may belong to an import in progress). Returns how many were deleted.
  Future<int> deleteOrphanBlobs(Set<String> referencedIds,
      {required Duration minAge}) async {
    final cutoff = DateTime.now().subtract(minAge);
    var n = 0;
    for (final id in await blobs.listIds()) {
      if (referencedIds.contains(id)) continue;
      final modified = await blobs.modifiedAt(id);
      if (modified == null || !modified.isBefore(cutoff)) continue;
      await blobs.delete(id);
      n++;
    }
    return n;
  }
}

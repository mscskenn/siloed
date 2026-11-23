// A vault whose blob store logs deletions, for tests of the deletion order.
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/vault/vault.dart';

/// A blob store that logs every delete as "delete" plus the id into [log], after
/// awaiting [beforeDelete] (so a test can look at the records at that moment).
class SpyBlobStore extends BlobStore {
  SpyBlobStore(super.dir, super.key, this.log);

  final List<String> log;
  Future<void> Function(String id)? beforeDelete;

  @override
  Future<void> delete(String id) async {
    await beforeDelete?.call(id);
    log.add('delete $id');
    return super.delete(id);
  }
}

/// A vault whose blob store is a [SpyBlobStore] over the same folder and key
/// as the inner (real) vault. The records are the inner vault's.
class SpyVault implements Vault {
  SpyVault._(this.inner, this.blobs);

  static Future<SpyVault> open(Directory dir) async {
    final key = await AesGcm.with256bits().newSecretKey();
    final inner = Vault.open(dir, key, deviceId: 'dev-test');
    final blobs = SpyBlobStore(
        Directory('${dir.path}${Platform.pathSeparator}blobs'), key, <String>[]);
    return SpyVault._(inner, blobs);
  }

  final Vault inner;

  @override
  final SpyBlobStore blobs;

  List<String> get log => blobs.log;

  @override
  String get deviceId => inner.deviceId;

  @override
  RecordStore get records => inner.records;

  @override
  Future<int> deleteOrphanBlobs(Set<String> referencedIds,
          {required Duration minAge}) =>
      inner.deleteOrphanBlobs(referencedIds, minAge: minAge);
}

import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/vault/vault.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  late SecretKey key;

  String p(String a, [String? b]) =>
      [root.path, a, ?b].join(Platform.pathSeparator);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('vault_');
    key = await AesGcm.with256bits().newSecretKey();
  });
  tearDown(() async => root.delete(recursive: true));

  test('open creates blobs/ and records/ and exposes the device id', () {
    final v = Vault.open(root, key, deviceId: 'dev-1');
    expect(Directory(p('blobs')).existsSync(), isTrue);
    expect(Directory(p('records')).existsSync(), isTrue);
    expect(v.deviceId, 'dev-1');
  });

  test('open deletes leftover .tmp files in both folders, keeps real files',
      () async {
    final v = Vault.open(root, key, deviceId: 'd');
    final blobId = await v.blobs.put(Uint8List.fromList([1, 2, 3]));
    await v.records.put(VaultRecord(
        id: 'r1', kind: 'k', deviceId: 'd', updatedAtMs: 1, body: {'a': 1}));
    File(p('blobs', 'x.tmp')).writeAsBytesSync([1]);
    File(p('blobs', '$blobId.tmp')).writeAsBytesSync([1]);
    File(p('records', 'y.tmp')).writeAsBytesSync([1]);
    File(p('records', 'r1.0123456789abcdef.tmp')).writeAsBytesSync([1]);
    File(p('blobs', '$blobId.0123456789abcdef.tmp')).writeAsBytesSync([1]);

    final v2 = Vault.open(root, key, deviceId: 'd');
    expect(File(p('blobs', 'x.tmp')).existsSync(), isFalse);
    expect(File(p('blobs', '$blobId.tmp')).existsSync(), isFalse);
    expect(File(p('records', 'y.tmp')).existsSync(), isFalse);
    expect(File(p('records', 'r1.0123456789abcdef.tmp')).existsSync(), isFalse);
    expect(File(p('blobs', '$blobId.0123456789abcdef.tmp')).existsSync(), isFalse);
    expect(await v2.blobs.get(blobId), [1, 2, 3]);
    expect((await v2.records.get('r1'))!.body, {'a': 1});
  });

  test('deleteOrphanBlobs deletes old unreferenced blobs only', () async {
    final v = Vault.open(root, key, deviceId: 'd');
    final kept = await v.blobs.put(Uint8List.fromList([1]));
    final oldOrphan = await v.blobs.put(Uint8List.fromList([2]));
    final newOrphan = await v.blobs.put(Uint8List.fromList([3]));
    final old = DateTime.now().subtract(const Duration(hours: 2));
    File(p('blobs', kept)).setLastModifiedSync(old);
    File(p('blobs', oldOrphan)).setLastModifiedSync(old);

    final n =
        await v.deleteOrphanBlobs({kept}, minAge: const Duration(hours: 1));
    expect(n, 1);
    expect((await v.blobs.listIds()).toSet(), {kept, newOrphan});
  });

  test('deleteOrphanBlobs with nothing to do returns 0', () async {
    final v = Vault.open(root, key, deviceId: 'd');
    expect(await v.deleteOrphanBlobs({}, minAge: Duration.zero), 0);
  });
}

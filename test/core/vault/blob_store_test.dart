import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/crypto/aead.dart';
import 'package:dockeeper/core/vault/blob_store.dart';
import 'package:flutter_test/flutter_test.dart';

const _piece = 1024;
const _overhead = 28;
const _stride = _piece + _overhead;

Uint8List _data(int n, [int seed = 1]) =>
    Uint8List.fromList(List.generate(n, (i) => (i * 31 + seed) & 0xff));

bool _contains(Uint8List hay, List<int> needle) {
  outer:
  for (var i = 0; i + needle.length <= hay.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (hay[i + j] != needle[j]) continue outer;
    }
    return true;
  }
  return false;
}

void main() {
  late Directory dir;
  late SecretKey key;
  late BlobStore store;

  File file(String id) => File('${dir.path}${Platform.pathSeparator}$id');

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('blobs_');
    key = await AesGcm.with256bits().newSecretKey();
    store = BlobStore(dir, key, pieceSize: _piece);
  });
  tearDown(() async => dir.delete(recursive: true));

  test('ids are random UUID v4 strings', () async {
    final a = await store.put(_data(5));
    final b = await store.put(_data(5));
    expect(a, isNot(b));
    expect(a,
        matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
  });

  for (final size in [0, 1, _piece - 1, _piece, _piece + 1, 3 * _piece]) {
    test('round trip at size $size, on-disk size is plaintext + 28 per piece',
        () async {
      final plain = _data(size);
      final id = await store.put(plain);
      expect(await store.get(id), plain);
      final pieces = size == 0 ? 1 : (size + _piece - 1) ~/ _piece;
      expect(file(id).lengthSync(), size + pieces * _overhead);
    });
  }

  test('empty blob is exactly 28 bytes on disk', () async {
    final id = await store.put(Uint8List(0));
    expect(file(id).lengthSync(), 28);
    expect(await store.get(id), isEmpty);
  });

  test('bytes on disk contain none of the plaintext', () async {
    final marker = utf8.encode('SECRET-PASSPORT-NUMBER-X1234567');
    final plain = Uint8List.fromList([...marker, ..._data(500)]);
    final id = await store.put(plain);
    final disk = file(id).readAsBytesSync();
    expect(_contains(disk, marker), isFalse);
    expect(_contains(disk, marker.sublist(0, 8)), isFalse);
  });

  test('exact AAD layout of a single-piece blob', () async {
    final plain = _data(10);
    final id = await store.put(plain);
    final aad = Uint8List.fromList([
      ...utf8.encode('dockeeper/blob/v1'),
      0,
      ...utf8.encode(id),
      0,
      0, 0, 0, 0, // piece index 0, big-endian
      1, // last piece
    ]);
    expect(await Aead.open(key, file(id).readAsBytesSync(), aad: aad), plain);
  });

  test('exact AAD of a middle piece: index big-endian, last flag 0', () async {
    final id = await store.put(_data(3 * _piece));
    final disk = file(id).readAsBytesSync();
    final aad = Uint8List.fromList([
      ...utf8.encode('dockeeper/blob/v1'),
      0,
      ...utf8.encode(id),
      0,
      0, 0, 0, 1,
      0,
    ]);
    final p1 = Uint8List.sublistView(disk, _stride, 2 * _stride);
    expect((await Aead.open(key, p1, aad: aad)).length, _piece);
  });

  test('wrong key throws AuthFailure', () async {
    final id = await store.put(_data(2000));
    final other = BlobStore(dir, await AesGcm.with256bits().newSecretKey(),
        pieceSize: _piece);
    await expectLater(other.get(id), throwsA(isA<AuthFailure>()));
  });

  test('a blob renamed to another id fails to open', () async {
    final id = await store.put(_data(2000));
    const other = '11111111-1111-4111-8111-111111111111';
    file(id).renameSync(file(other).path);
    await expectLater(store.get(other), throwsA(isA<AuthFailure>()));
  });

  group('tampering with a three-piece blob', () {
    late String id;
    late Uint8List disk;
    setUp(() async {
      id = await store.put(_data(3 * _piece - 100));
      disk = file(id).readAsBytesSync();
    });

    Uint8List p(int i) => disk.sublist(i * _stride,
        (i + 1) * _stride > disk.length ? disk.length : (i + 1) * _stride);

    Future<void> expectFails(List<int> bytes) async {
      file(id).writeAsBytesSync(bytes);
      await expectLater(store.get(id), throwsA(isA<AuthFailure>()));
    }

    test('untouched copy opens', () async {
      expect(await store.get(id), _data(3 * _piece - 100));
    });
    test('reordered pieces', () => expectFails([...p(1), ...p(0), ...p(2)]));
    test('first and last swapped', () => expectFails([...p(2), ...p(1), ...p(0)]));
    test('dropped last piece', () => expectFails([...p(0), ...p(1)]));
    test('dropped first piece', () => expectFails([...p(1), ...p(2)]));
    test('dropped middle piece', () => expectFails([...p(0), ...p(2)]));
    test('duplicated piece', () => expectFails([...p(0), ...p(1), ...p(1), ...p(2)]));
    test('appended copied piece', () => expectFails([...disk, ...p(0)]));
    test('truncated mid-piece', () => expectFails(disk.sublist(0, disk.length - 10)));
    test('truncated inside the first piece', () => expectFails(disk.sublist(0, 20)));
    test('truncated to less than one piece header', () => expectFails(disk.sublist(0, 5)));
    test('empty file', () => expectFails(<int>[]));
    test('one flipped bit', () {
      final c = Uint8List.fromList(disk);
      c[_stride + 40] ^= 1;
      return expectFails(c);
    });
  });

  test('a single-piece blob with a dropped tail or an appended piece fails',
      () async {
    final id = await store.put(_data(100));
    final disk = file(id).readAsBytesSync();
    file(id).writeAsBytesSync([...disk, ...disk]);
    await expectLater(store.get(id), throwsA(isA<AuthFailure>()));
    file(id).writeAsBytesSync(disk.sublist(0, disk.length - 1));
    await expectLater(store.get(id), throwsA(isA<AuthFailure>()));
  });

  test('default 1 MiB pieces: 2.5 MiB makes three pieces and round trips',
      () async {
    final real = BlobStore(dir, key);
    final plain = _data(2 * 1048576 + 524288);
    final id = await real.put(plain);
    expect(file(id).lengthSync(), plain.length + 3 * 28);
    expect(await real.get(id), plain);
  });

  test('over 100 MiB is rejected with FileTooLarge and writes nothing',
      () async {
    final big = Uint8List(BlobStore.maxBytes + 1);
    await expectLater(
        store.put(big),
        throwsA(isA<FileTooLarge>()
            .having((e) => e.limit, 'limit', 104857600)
            .having((e) => e.size, 'size', 104857601)));
    expect(dir.listSync(), isEmpty);
  });

  test('unknown id throws BlobNotFound', () async {
    await expectLater(store.get('11111111-1111-4111-8111-111111111111'),
        throwsA(isA<BlobNotFound>()));
  });

  test('ids that could escape the folder are rejected', () async {
    for (final bad in ['', '../x', 'a/b', r'a\b', 'a.b', 'x' * 65, 'a b']) {
      await expectLater(store.get(bad), throwsArgumentError, reason: bad);
      await expectLater(store.delete(bad), throwsArgumentError, reason: bad);
    }
  });

  test('delete removes the blob and is harmless for a missing one', () async {
    final id = await store.put(_data(10));
    await store.delete(id);
    expect(file(id).existsSync(), isFalse);
    await store.delete(id);
    await expectLater(store.get(id), throwsA(isA<BlobNotFound>()));
  });

  test('listIds lists blobs and ignores .tmp files and other names', () async {
    final a = await store.put(_data(10));
    final b = await store.put(_data(2000));
    file('$a.tmp').writeAsBytesSync([1]);
    file('junk.txt').writeAsBytesSync([1]);
    expect((await store.listIds())..sort(), [a, b]..sort());
  });
}

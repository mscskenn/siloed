import 'dart:io';
import 'dart:typed_data';

import 'package:dockeeper/core/vault/atomic_file.dart';
import 'package:flutter_test/flutter_test.dart';

List<String> _tmpFiles(Directory d) => d
    .listSync()
    .map((e) => e.path)
    .where((p) => p.endsWith('.tmp'))
    .toList();

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('atomic_'));
  tearDown(() async => dir.delete(recursive: true));

  File f(String name) => File('${dir.path}${Platform.pathSeparator}$name');

  test('writes new file and replaces an existing one, leaving no .tmp',
      () async {
    final t = f('a');
    await AtomicFile.write(t, Uint8List.fromList([1, 2, 3]));
    expect(await t.readAsBytes(), [1, 2, 3]);
    await AtomicFile.write(t, Uint8List.fromList([9]));
    expect(await t.readAsBytes(), [9]);
    expect(_tmpFiles(dir), isEmpty);
  });

  test('a failed write keeps the previous target and removes the .tmp',
      () async {
    // A directory at the target path makes the final rename fail, after the
    // .tmp has been written: the same cleanup path as a full disk.
    final t = f('blocked');
    await Directory(t.path).create();
    await expectLater(
        AtomicFile.write(t, Uint8List.fromList([1, 2, 3])),
        throwsA(isA<FileSystemException>()));
    expect(_tmpFiles(dir), isEmpty);
    expect(Directory(t.path).existsSync(), isTrue);
  });

  test('concurrent writes to one target leave exactly one of the payloads',
      () async {
    final t = f('race');
    for (var round = 0; round < 20; round++) {
      final a = Uint8List.fromList(List.filled(300000, 1));
      final b = Uint8List.fromList(List.filled(1000, 2));
      // On Windows the loser of the final rename can get "access denied"
      // (the target is briefly busy); that is a clean failure, not
      // corruption, so count successes instead of requiring both to pass.
      final results = await Future.wait([
        AtomicFile.write(t, a).then((_) => true, onError: (_) => false),
        AtomicFile.write(t, b).then((_) => true, onError: (_) => false),
      ]);
      expect(results.contains(true), isTrue, reason: 'at least one succeeds');
      final got = await t.readAsBytes();
      expect(got.length == a.length || got.length == b.length, isTrue,
          reason: 'length ${got.length}');
      final v = got.first;
      expect(got.every((x) => x == v), isTrue, reason: 'mixed bytes');
      expect(v == 1 ? got.length == a.length : got.length == b.length, isTrue);
      expect(_tmpFiles(dir), isEmpty);
    }
  });
}

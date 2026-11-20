import 'dart:io';
import 'dart:typed_data';

import 'package:dockeeper/core/vault/atomic_file.dart';
import 'package:flutter_test/flutter_test.dart';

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
    expect(f('a.tmp').existsSync(), isFalse);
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
    expect(f('blocked.tmp').existsSync(), isFalse);
    expect(Directory(t.path).existsSync(), isTrue);
  });

  test('a failed write to a replaceable target leaves the old bytes', () async {
    final t = f('keep');
    await AtomicFile.write(t, Uint8List.fromList([7, 7]));
    // Writing into a missing directory fails before rename; target untouched.
    final bad = File('${dir.path}${Platform.pathSeparator}nodir${Platform.pathSeparator}x');
    await expectLater(AtomicFile.write(bad, Uint8List.fromList([1])),
        throwsA(isA<FileSystemException>()));
    expect(await t.readAsBytes(), [7, 7]);
  });
}

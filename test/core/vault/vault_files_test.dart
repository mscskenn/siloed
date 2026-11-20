import 'dart:io';

import 'package:dockeeper/core/crypto/aead.dart';
import 'package:dockeeper/core/crypto/kdf.dart';
import 'package:dockeeper/core/crypto/key_hierarchy.dart';
import 'package:dockeeper/core/vault/vault_files.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('vf_'));
  tearDown(() async => dir.delete(recursive: true));

  test('exists is false until a header is written', () async {
    final files = VaultFiles(dir);
    expect(files.exists, isFalse);
    final v = await KeyHierarchy.create('correct horse battery',
        kdf: const KdfParams(1024, 1, 1));
    await files.writeHeader(v.header);
    expect(files.exists, isTrue);
  });

  test('header survives disk; both unlock paths return the original data key',
      () async {
    final v = await KeyHierarchy.create('correct horse battery',
        hint: 'a hint', kdf: const KdfParams(1024, 1, 1));
    await VaultFiles(dir).writeHeader(v.header);
    final back = await VaultFiles(dir).readHeader();
    expect(back.hint, 'a hint');
    final original = await v.dataKey.extractBytes();
    final a = await KeyHierarchy.unlockWithPassword(back, 'correct horse battery');
    final b = await KeyHierarchy.unlockWithRecoveryKey(back, v.recoveryKey);
    expect(await a.extractBytes(), original);
    expect(await b.extractBytes(), original);
    await expectLater(KeyHierarchy.unlockWithPassword(back, 'wrong password'),
        throwsA(isA<AuthFailure>()));
  });

  test('header file is vault.json and holds no raw key material', () async {
    final v = await KeyHierarchy.create('correct horse battery',
        kdf: const KdfParams(1024, 1, 1));
    await VaultFiles(dir).writeHeader(v.header);
    final text =
        File('${dir.path}${Platform.pathSeparator}vault.json').readAsStringSync();
    expect(text, isNot(contains('correct horse battery')));
    expect(text, isNot(contains(v.recoveryKey.replaceAll('-', ''))));
  });

  test('overwriting the header leaves no .tmp', () async {
    final v = await KeyHierarchy.create('correct horse battery',
        kdf: const KdfParams(1024, 1, 1));
    final files = VaultFiles(dir);
    await files.writeHeader(v.header);
    await files.writeHeader(v.header);
    expect(dir.listSync().map((e) => e.path.split(Platform.pathSeparator).last),
        ['vault.json']);
  });

  test('bad JSON throws FormatException', () async {
    File('${dir.path}${Platform.pathSeparator}vault.json')
        .writeAsStringSync('{not json');
    await expectLater(VaultFiles(dir).readHeader(), throwsFormatException);
    File('${dir.path}${Platform.pathSeparator}vault.json')
        .writeAsStringSync('[1,2]');
    await expectLater(VaultFiles(dir).readHeader(), throwsFormatException);
  });
}

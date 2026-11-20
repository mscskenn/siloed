import 'package:dockeeper/core/crypto/kdf.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('standard params', () {
    expect(KdfParams.standard.memoryKiB, 65536);
    expect(KdfParams.standard.iterations, 3);
    expect(KdfParams.standard.parallelism, 1);
  });

  test('json round trip and value equality', () {
    const p = KdfParams(1024, 2, 1);
    expect(KdfParams.fromJson(p.toJson()), p);
    expect(KdfParams.fromJson(p.toJson()).hashCode, p.hashCode);
    expect(p, isNot(KdfParams.standard));
  });

  test('fromJson rejects missing, non-integer and non-positive values', () {
    for (final bad in <Map<String, dynamic>>[
      {},
      {'memoryKiB': 1024, 'iterations': 1},
      {'memoryKiB': '1024', 'iterations': 1, 'parallelism': 1},
      {'memoryKiB': 1024.5, 'iterations': 1, 'parallelism': 1},
      {'memoryKiB': 0, 'iterations': 1, 'parallelism': 1},
      {'memoryKiB': 1024, 'iterations': -1, 'parallelism': 1},
      {'memoryKiB': 1024, 'iterations': 1, 'parallelism': 0},
    ]) {
      expect(() => KdfParams.fromJson(bad), throwsFormatException,
          reason: '$bad');
    }
  });

  test('deriveKey is deterministic and depends on password and salt', () async {
    const p = KdfParams(1024, 1, 1);
    final salt = List<int>.generate(16, (i) => i);
    final a = await deriveArgon2idKey([1, 2, 3], salt, p);
    final b = await deriveArgon2idKey([1, 2, 3], salt, p);
    final c = await deriveArgon2idKey([1, 2, 4], salt, p);
    final d = await deriveArgon2idKey([1, 2, 3], List<int>.filled(16, 9), p);
    expect(await a.extractBytes(), hasLength(32));
    expect(await a.extractBytes(), await b.extractBytes());
    expect(await a.extractBytes(), isNot(await c.extractBytes()));
    expect(await a.extractBytes(), isNot(await d.extractBytes()));
  });
}

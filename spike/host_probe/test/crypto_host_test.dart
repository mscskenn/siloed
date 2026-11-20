import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('host: cryptography AES-256-GCM + Argon2id (small params)', () async {
    final algo = AesGcm.with256bits();
    final key = await algo.newSecretKey();
    final data = Uint8List.fromList(List.generate(1000, (i) => i & 0xff));
    final box = await algo.encrypt(data, secretKey: key);
    final back = await algo.decrypt(box, secretKey: key);
    expect(back, data);
    // ignore: avoid_print
    print('HOST crypto AesGcm=${algo.runtimeType}');
    final argon = Argon2id(memory: 1024, parallelism: 1, iterations: 1, hashLength: 32);
    final k = await argon.deriveKey(
        secretKey: SecretKey('pw'.codeUnits), nonce: List.generate(16, (i) => i));
    expect((await k.extractBytes()).length, 32);
    // ignore: avoid_print
    print('HOST crypto Argon2id=${argon.runtimeType} OK');
  });
}

import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/crypto/aead.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _bytes(int n) =>
    Uint8List.fromList(List<int>.generate(n, (i) => (i * 7 + 3) & 0xff));

void main() {
  late SecretKey key;
  setUp(() async {
    key = SecretKey(List<int>.generate(32, (i) => i));
  });

  test('round trip equals input and has nonce + tag overhead', () async {
    final plain = _bytes(1000);
    final sealed = await Aead.seal(key, plain);
    expect(sealed.length, plain.length + 28);
    expect(await Aead.open(key, sealed), plain);
  });

  test('empty plaintext round trips', () async {
    final sealed = await Aead.seal(key, Uint8List(0));
    expect(sealed.length, 28);
    expect(await Aead.open(key, sealed), isEmpty);
  });

  test('flipping any single byte of the sealed buffer throws AuthFailure',
      () async {
    final sealed = await Aead.seal(key, _bytes(64));
    for (var i = 0; i < sealed.length; i++) {
      final bad = Uint8List.fromList(sealed);
      bad[i] ^= 0x01;
      await expectLater(Aead.open(key, bad), throwsA(isA<AuthFailure>()),
          reason: 'byte $i');
    }
  });

  test('wrong key throws AuthFailure', () async {
    final sealed = await Aead.seal(key, _bytes(32));
    final other = SecretKey(List<int>.generate(32, (i) => 255 - i));
    await expectLater(Aead.open(other, sealed), throwsA(isA<AuthFailure>()));
  });

  test('two seals of the same plaintext differ', () async {
    final plain = _bytes(48);
    final a = await Aead.seal(key, plain);
    final b = await Aead.seal(key, plain);
    expect(a, isNot(b));
    expect(a.sublist(0, 12), isNot(b.sublist(0, 12)));
  });

  test('AAD mismatch throws, matching AAD opens', () async {
    final plain = _bytes(20);
    final aad = Uint8List.fromList([1, 2, 3]);
    final sealed = await Aead.seal(key, plain, aad: aad);
    expect(await Aead.open(key, sealed, aad: aad), plain);
    await expectLater(
        Aead.open(key, sealed, aad: Uint8List.fromList([1, 2, 4])),
        throwsA(isA<AuthFailure>()));
    await expectLater(Aead.open(key, sealed), throwsA(isA<AuthFailure>()));
  });

  test('input shorter than 28 bytes throws AuthFailure, never RangeError',
      () async {
    for (final n in [0, 1, 11, 12, 27]) {
      await expectLater(
          Aead.open(key, Uint8List(n)), throwsA(isA<AuthFailure>()),
          reason: 'length $n');
    }
  });

  test('AuthFailure message carries no detail', () {
    expect(AuthFailure().toString(), 'AuthFailure');
  });
}

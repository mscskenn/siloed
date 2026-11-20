import 'dart:typed_data';

import 'package:dockeeper/core/crypto/recovery_key.dart';
import 'package:flutter_test/flutter_test.dart';

const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

void main() {
  test('generate has 26 Crockford characters in groups of 4', () {
    for (var n = 0; n < 50; n++) {
      final k = RecoveryKey.generate();
      expect(k, matches(RegExp(r'^([0-9A-Z]{4}-){6}[0-9A-Z]{2}$')));
      final flat = k.replaceAll('-', '');
      expect(flat.length, 26);
      for (final c in flat.split('')) {
        expect(_alphabet.contains(c), isTrue, reason: c);
      }
      expect('01234567'.contains(flat[0]), isTrue);
    }
  });

  test('generate gives different keys', () {
    expect(RecoveryKey.generate(), isNot(RecoveryKey.generate()));
  });

  test('normalize ignores case, spaces and dashes', () {
    expect(RecoveryKey.normalize('0bcd-efgh jkmn-pqrs tvwx-yz01 23'),
        '0BCDEFGHJKMNPQRSTVWXYZ0123');
    expect(RecoveryKey.normalize(' 0123 4567 89AB CDEF GHJK MNPQ RS '),
        '0123456789ABCDEFGHJKMNPQRS');
  });

  test('O equals 0, I and L equal 1', () {
    expect(RecoveryKey.normalize('O123456789ABCDEFGHJKMNPQRS'),
        RecoveryKey.normalize('0123456789ABCDEFGHJKMNPQRS'));
    expect(RecoveryKey.normalize('I123456789ABCDEFGHJKMNPQRS'),
        RecoveryKey.normalize('1123456789ABCDEFGHJKMNPQRS'));
    expect(RecoveryKey.normalize('l123456789ABCDEFGHJKMNPQRS'),
        RecoveryKey.normalize('1123456789ABCDEFGHJKMNPQRS'));
  });

  test('bad length or characters throw FormatException', () {
    expect(() => RecoveryKey.normalize(''), throwsFormatException);
    expect(() => RecoveryKey.normalize('0123456789ABCDEFGHJKMNPQR'),
        throwsFormatException);
    expect(() => RecoveryKey.normalize('0123456789ABCDEFGHJKMNPQRST'),
        throwsFormatException);
    expect(() => RecoveryKey.normalize('U123456789ABCDEFGHJKMNPQRS'),
        throwsFormatException);
    expect(() => RecoveryKey.normalize('0123456789ABCDEFGHJKMNPQR!'),
        throwsFormatException);
    // First character must be 0-7 (only 128 bits).
    expect(() => RecoveryKey.normalize('8123456789ABCDEFGHJKMNPQRS'),
        throwsFormatException);
  });

  test('FormatException message does not echo the input', () {
    try {
      RecoveryKey.normalize('SECRETSECRETSECRET!');
      fail('should throw');
    } on FormatException catch (e) {
      expect(e.toString(), isNot(contains('SECRET')));
    }
  });

  test('bytes round trip through the string form', () {
    for (final bytes in [
      Uint8List(16),
      Uint8List.fromList(List.filled(16, 255)),
      Uint8List.fromList(List.generate(16, (i) => i * 17)),
    ]) {
      final s = RecoveryKey.encode(bytes);
      expect(s.length, 26);
      expect(RecoveryKey.toBytes(s), bytes);
    }
    final k = RecoveryKey.generate();
    final n = RecoveryKey.normalize(k);
    expect(RecoveryKey.encode(RecoveryKey.toBytes(n)), n);
  });

  test('all-ones bytes encode to 7ZZZ...', () {
    expect(RecoveryKey.encode(Uint8List.fromList(List.filled(16, 255))),
        '7ZZZZZZZZZZZZZZZZZZZZZZZZZ');
  });
}

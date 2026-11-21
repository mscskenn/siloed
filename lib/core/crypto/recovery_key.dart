import 'dart:typed_data';

import 'secure_random.dart';

/// 128 random bits as a 130-bit big-endian Crockford base32 number:
/// 26 characters, the first one 0-7 (the top 2 of 130 bits are zero).
class RecoveryKey {
  RecoveryKey._();

  static const String _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  static const int _length = 26;
  static const int _byteLength = 16;

  /// New key in display form: groups of 4 separated by dashes.
  static String generate() =>
      _display(encode(secureRandomBytes(_byteLength)));

  /// Canonical 26-character form of 16 bytes.
  static String encode(Uint8List bytes) {
    if (bytes.length != _byteLength) {
      throw ArgumentError('Recovery key needs 16 bytes');
    }
    var n = BigInt.zero;
    for (final b in bytes) {
      n = (n << 8) | BigInt.from(b);
    }
    final chars = List<String>.filled(_length, '0');
    final mask = BigInt.from(31);
    for (var i = _length - 1; i >= 0; i--) {
      chars[i] = _alphabet[(n & mask).toInt()];
      n >>= 5;
    }
    return chars.join();
  }

  /// Upper-cases and removes spaces and dashes; maps O to 0, I and L to 1.
  /// No length or alphabet check (for comparing a partly typed key).
  static String clean(String input) => input
      .replaceAll(RegExp(r'[\s-]'), '')
      .toUpperCase()
      .replaceAll('O', '0')
      .replaceAll('I', '1')
      .replaceAll('L', '1');

  /// Ignores case, spaces and dashes; maps O to 0, I and L to 1. Returns the
  /// 26-character canonical form or throws [FormatException] (the message
  /// never contains the input).
  static String normalize(String input) {
    final s = clean(input);
    if (s.length != _length) {
      throw const FormatException('Recovery key has the wrong length');
    }
    for (var i = 0; i < s.length; i++) {
      if (!_alphabet.contains(s[i])) {
        throw const FormatException('Recovery key has an invalid character');
      }
    }
    if (!'01234567'.contains(s[0])) {
      throw const FormatException('Recovery key is not valid');
    }
    return s;
  }

  /// The 16 bytes behind a canonical (already normalized) key.
  static Uint8List toBytes(String normalized) {
    if (normalized.length != _length) {
      throw const FormatException('Recovery key has the wrong length');
    }
    var n = BigInt.zero;
    for (var i = 0; i < _length; i++) {
      final v = _alphabet.indexOf(normalized[i]);
      if (v < 0) {
        throw const FormatException('Recovery key has an invalid character');
      }
      n = (n << 5) | BigInt.from(v);
    }
    if (n >> 128 != BigInt.zero) {
      throw const FormatException('Recovery key is not valid');
    }
    final out = Uint8List(_byteLength);
    final mask = BigInt.from(255);
    for (var i = _byteLength - 1; i >= 0; i--) {
      out[i] = (n & mask).toInt();
      n >>= 8;
    }
    return out;
  }

  static String _display(String canonical) {
    final parts = <String>[];
    for (var i = 0; i < canonical.length; i += 4) {
      parts.add(canonical.substring(
          i, i + 4 > canonical.length ? canonical.length : i + 4));
    }
    return parts.join('-');
  }
}

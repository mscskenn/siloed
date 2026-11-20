import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Thrown when authenticated decryption fails (wrong key, wrong password,
/// tampered or truncated data, wrong AAD). Deliberately carries no detail.
class AuthFailure implements Exception {
  const AuthFailure();

  @override
  String toString() => 'AuthFailure';
}

final Random _secure = Random.secure();

/// [length] random bytes from the operating system's secure generator.
Uint8List secureRandomBytes(int length) {
  final out = Uint8List(length);
  for (var i = 0; i < length; i++) {
    out[i] = _secure.nextInt(256);
  }
  return out;
}

/// AES-256-GCM. Sealed layout: 12-byte random nonce || ciphertext || 16-byte
/// tag. The whole buffer is sealed in one piece; chunking is the caller's job.
class Aead {
  Aead._();

  static const int nonceLength = 12;
  static const int tagLength = 16;

  static final AesGcm _algo = AesGcm.with256bits();

  static Future<Uint8List> seal(SecretKey key, Uint8List plaintext,
      {Uint8List? aad}) async {
    final box = await _algo.encrypt(
      plaintext,
      secretKey: key,
      nonce: secureRandomBytes(nonceLength),
      aad: aad ?? const <int>[],
    );
    return box.concatenation();
  }

  /// Throws [AuthFailure] for any failure, including input that is too short.
  static Future<Uint8List> open(SecretKey key, Uint8List sealed,
      {Uint8List? aad}) async {
    if (sealed.length < nonceLength + tagLength) throw const AuthFailure();
    try {
      final box = SecretBox.fromConcatenation(
        sealed,
        nonceLength: nonceLength,
        macLength: tagLength,
      );
      final clear = await _algo.decrypt(
        box,
        secretKey: key,
        aad: aad ?? const <int>[],
      );
      return Uint8List.fromList(clear);
    } catch (_) {
      throw const AuthFailure();
    }
  }
}

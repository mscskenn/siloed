import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'aead.dart';
import 'kdf.dart';
import 'recovery_key.dart';
import 'vault_header.dart';

class NewVault {
  final VaultHeader header;
  final String recoveryKey;
  final SecretKey dataKey;

  const NewVault(
      {required this.header, required this.recoveryKey, required this.dataKey});
}

/// Random data key, wrapped once by the master password (Argon2id) and once by
/// the printed recovery key (HKDF-SHA256). Wrapping is AES-256-GCM.
class KeyHierarchy {
  KeyHierarchy._();

  static const int _minPasswordLength = 8;
  static final List<int> _recoveryInfo = utf8.encode('dockeeper/recovery-kek/v1');

  static Future<NewVault> create(String masterPassword,
      {String? hint, KdfParams kdf = KdfParams.standard}) async {
    final cleanHint = _cleanHint(hint);
    validateNewPassword(masterPassword, hint: cleanHint);

    final dataKeyBytes = secureRandomBytes(32);
    final dataKey = SecretKey(dataKeyBytes);
    final salt = secureRandomBytes(16);
    final recoveryKey = RecoveryKey.generate();

    final wrappedByPassword = await _wrapWithPassword(
        masterPassword, salt, kdf, dataKeyBytes);
    final wrappedByRecovery = await _wrapWithRecovery(
        RecoveryKey.normalize(recoveryKey), dataKeyBytes);

    final header = VaultHeader(
      version: VaultHeader.currentVersion,
      deviceId: _newUuidV4(),
      kdf: kdf,
      passwordSalt: salt,
      wrappedByPassword: wrappedByPassword,
      wrappedByRecovery: wrappedByRecovery,
      hint: cleanHint,
    );
    return NewVault(header: header, recoveryKey: recoveryKey, dataKey: dataKey);
  }

  static Future<SecretKey> unlockWithPassword(
      VaultHeader h, String password) async {
    final kek = await deriveArgon2idKey(
        utf8.encode(password), h.passwordSalt, h.kdf);
    return _unwrap(kek, h.wrappedByPassword);
  }

  /// Throws [FormatException] for a malformed key, [AuthFailure] for a wrong one.
  static Future<SecretKey> unlockWithRecoveryKey(
      VaultHeader h, String recoveryKey) async {
    final kek = await _recoveryKek(RecoveryKey.normalize(recoveryKey));
    return _unwrap(kek, h.wrappedByRecovery);
  }

  static Future<VaultHeader> rewrapPassword(
      VaultHeader h, SecretKey dataKey, String newPassword) async {
    validateNewPassword(newPassword, hint: h.hint);
    final salt = secureRandomBytes(16);
    final wrapped = await _wrapWithPassword(
        newPassword, salt, h.kdf, await dataKey.extractBytes());
    return VaultHeader(
      version: h.version,
      deviceId: h.deviceId,
      kdf: h.kdf,
      passwordSalt: salt,
      wrappedByPassword: wrapped,
      wrappedByRecovery: h.wrappedByRecovery,
      hint: h.hint,
    );
  }

  static Future<({VaultHeader header, String recoveryKey})> rotateRecoveryKey(
      VaultHeader h, SecretKey dataKey) async {
    final recoveryKey = RecoveryKey.generate();
    final wrapped = await _wrapWithRecovery(
        RecoveryKey.normalize(recoveryKey), await dataKey.extractBytes());
    final header = VaultHeader(
      version: h.version,
      deviceId: h.deviceId,
      kdf: h.kdf,
      passwordSalt: h.passwordSalt,
      wrappedByPassword: h.wrappedByPassword,
      wrappedByRecovery: wrapped,
      hint: h.hint,
    );
    return (header: header, recoveryKey: recoveryKey);
  }

  /// Throws [ArgumentError] (messages never contain the password) when the
  /// password has fewer than 8 characters or the hint contains the password.
  static void validateNewPassword(String password, {String? hint}) {
    if (password.runes.length < _minPasswordLength) {
      throw ArgumentError('Password is too short');
    }
    if (hint != null &&
        hint.toLowerCase().contains(password.toLowerCase())) {
      throw ArgumentError('Hint must not contain the password');
    }
  }

  static String? _cleanHint(String? hint) =>
      (hint == null || hint.trim().isEmpty) ? null : hint;

  static Future<Uint8List> _wrapWithPassword(
      String password, Uint8List salt, KdfParams kdf, List<int> dataKey) async {
    final kek = await deriveArgon2idKey(utf8.encode(password), salt, kdf);
    return Aead.seal(kek, Uint8List.fromList(dataKey));
  }

  static Future<Uint8List> _wrapWithRecovery(
      String normalizedKey, List<int> dataKey) async {
    final kek = await _recoveryKek(normalizedKey);
    return Aead.seal(kek, Uint8List.fromList(dataKey));
  }

  static Future<SecretKey> _recoveryKek(String normalizedKey) {
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    return hkdf.deriveKey(
      secretKey: SecretKey(RecoveryKey.toBytes(normalizedKey)),
      nonce: const <int>[],
      info: _recoveryInfo,
    );
  }

  static Future<SecretKey> _unwrap(SecretKey kek, Uint8List wrapped) async {
    final bytes = await Aead.open(kek, wrapped);
    if (bytes.length != 32) throw const AuthFailure();
    return SecretKey(bytes);
  }

  static String _newUuidV4() {
    final b = secureRandomBytes(16);
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
        '${h.substring(16, 20)}-${h.substring(20)}';
  }
}

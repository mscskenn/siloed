import 'dart:convert';
import 'dart:typed_data';

import 'kdf.dart';

/// Public, non-secret vault metadata. Holds only wrapped keys, never raw ones.
class VaultHeader {
  static const int currentVersion = 1;

  final int version;
  final String deviceId;
  final KdfParams kdf;
  final Uint8List passwordSalt;
  final Uint8List wrappedByPassword;
  final Uint8List wrappedByRecovery;
  final String? hint;

  VaultHeader({
    required this.version,
    required this.deviceId,
    required this.kdf,
    required this.passwordSalt,
    required this.wrappedByPassword,
    required this.wrappedByRecovery,
    this.hint,
  });

  Map<String, dynamic> toJson() => {
        'version': version,
        'deviceId': deviceId,
        'kdf': kdf.toJson(),
        'passwordSalt': base64Encode(passwordSalt),
        'wrappedByPassword': base64Encode(wrappedByPassword),
        'wrappedByRecovery': base64Encode(wrappedByRecovery),
        if (hint != null) 'hint': hint,
      };

  factory VaultHeader.fromJson(Map<String, dynamic> json) {
    final version = json['version'];
    if (version is! int) {
      throw const FormatException('Vault header: bad version');
    }
    if (version != currentVersion) {
      throw const FormatException('Vault header: unsupported version');
    }
    final deviceId = json['deviceId'];
    if (deviceId is! String) {
      throw const FormatException('Vault header: bad deviceId');
    }
    final kdf = json['kdf'];
    if (kdf is! Map) {
      throw const FormatException('Vault header: bad kdf');
    }
    Uint8List bytes(String name, int length) {
      final v = json[name];
      if (v is! String) throw FormatException('Vault header: bad $name');
      final Uint8List decoded;
      try {
        decoded = Uint8List.fromList(base64Decode(v));
      } on FormatException {
        throw FormatException('Vault header: bad $name');
      }
      if (decoded.length != length) {
        throw FormatException('Vault header: bad $name');
      }
      return decoded;
    }

    final hint = json['hint'];
    if (hint != null && hint is! String) {
      throw const FormatException('Vault header: bad hint');
    }
    return VaultHeader(
      version: version,
      deviceId: deviceId,
      kdf: KdfParams.fromJson(Map<String, dynamic>.from(kdf)),
      passwordSalt: bytes('passwordSalt', 16),
      wrappedByPassword: bytes('wrappedByPassword', 60),
      wrappedByRecovery: bytes('wrappedByRecovery', 60),
      hint: hint as String?,
    );
  }
}

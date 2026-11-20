import 'dart:convert';
import 'dart:typed_data';

import 'package:dockeeper/core/crypto/kdf.dart';
import 'package:dockeeper/core/crypto/vault_header.dart';
import 'package:flutter_test/flutter_test.dart';

VaultHeader _header({String? hint = 'my street'}) => VaultHeader(
      version: 1,
      deviceId: '123e4567-e89b-42d3-a456-426614174000',
      kdf: const KdfParams(1024, 1, 1),
      passwordSalt: Uint8List.fromList(List.generate(16, (i) => i)),
      wrappedByPassword: Uint8List.fromList(List.generate(60, (i) => i + 1)),
      wrappedByRecovery: Uint8List.fromList(List.generate(60, (i) => i + 2)),
      hint: hint,
    );

void main() {
  test('json round trip', () {
    final h = _header();
    final back = VaultHeader.fromJson(
        jsonDecode(jsonEncode(h.toJson())) as Map<String, dynamic>);
    expect(back.version, 1);
    expect(back.deviceId, h.deviceId);
    expect(back.kdf, h.kdf);
    expect(back.passwordSalt, h.passwordSalt);
    expect(back.wrappedByPassword, h.wrappedByPassword);
    expect(back.wrappedByRecovery, h.wrappedByRecovery);
    expect(back.hint, 'my street');
  });

  test('bytes are standard base64 with padding, absent hint is omitted', () {
    final j = _header(hint: null).toJson();
    expect(j['passwordSalt'], base64Encode(List.generate(16, (i) => i)));
    expect(j['passwordSalt'], endsWith('=='));
    expect(j.containsKey('hint'), isFalse);
    expect(VaultHeader.fromJson(j).hint, isNull);
  });

  test('fromJson rejects missing or wrong-typed fields', () {
    final good = _header().toJson();
    for (final key in [
      'version',
      'deviceId',
      'kdf',
      'passwordSalt',
      'wrappedByPassword',
      'wrappedByRecovery',
    ]) {
      final missing = Map<String, dynamic>.of(good)..remove(key);
      expect(() => VaultHeader.fromJson(missing), throwsFormatException,
          reason: 'missing $key');
      final wrong = Map<String, dynamic>.of(good)..[key] = true;
      expect(() => VaultHeader.fromJson(wrong), throwsFormatException,
          reason: 'wrong type $key');
    }
    final badB64 = Map<String, dynamic>.of(good)..['passwordSalt'] = '!!!';
    expect(() => VaultHeader.fromJson(badB64), throwsFormatException);
    final badHint = Map<String, dynamic>.of(good)..['hint'] = 5;
    expect(() => VaultHeader.fromJson(badHint), throwsFormatException);
  });

  test('fromJson enforces exact byte lengths', () {
    final good = _header().toJson();
    String b64(int n) => base64Encode(List.filled(n, 1));
    for (final c in [
      ('passwordSalt', 15),
      ('passwordSalt', 17),
      ('wrappedByPassword', 59),
      ('wrappedByPassword', 61),
      ('wrappedByRecovery', 59),
      ('wrappedByRecovery', 61),
    ]) {
      final j = Map<String, dynamic>.of(good)..[c.$1] = b64(c.$2);
      expect(() => VaultHeader.fromJson(j), throwsFormatException,
          reason: '${c.$1} ${c.$2}');
    }
  });

  test('fromJson rejects unsupported version', () {
    final j = _header().toJson()..['version'] = 2;
    expect(() => VaultHeader.fromJson(j), throwsFormatException);
  });
}

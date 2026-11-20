import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/crypto/aead.dart';
import 'package:dockeeper/core/crypto/kdf.dart';
import 'package:dockeeper/core/crypto/key_hierarchy.dart';
import 'package:dockeeper/core/crypto/recovery_key.dart';
import 'package:dockeeper/core/crypto/vault_header.dart';
import 'package:flutter_test/flutter_test.dart';

const _fast = KdfParams(1024, 1, 1);
const _pw = 'correct horse battery';

String _hex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('rewrapPassword and rotateRecoveryKey reject a data key that is not 32 bytes',
      () async {
    final v = await KeyHierarchy.create(_pw, kdf: _fast);
    final short = SecretKey(List.filled(16, 1));
    await expectLater(
        KeyHierarchy.rewrapPassword(v.header, short, 'a brand new password'),
        throwsArgumentError);
    await expectLater(
        KeyHierarchy.rotateRecoveryKey(v.header, short), throwsArgumentError);
  });

  test('create then unlockWithPassword returns the data key', () async {
    final v = await KeyHierarchy.create(_pw, kdf: _fast);
    final k = await KeyHierarchy.unlockWithPassword(v.header, _pw);
    expect(await k.extractBytes(), await v.dataKey.extractBytes());
    expect(await v.dataKey.extractBytes(), hasLength(32));
    expect(v.header.kdf, _fast);
    expect(v.header.version, 1);
    expect(v.header.passwordSalt, hasLength(16));
    expect(
        v.header.deviceId,
        matches(RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    // 12 nonce + 32 key + 16 tag
    expect(v.header.wrappedByPassword, hasLength(60));
    expect(v.header.wrappedByRecovery, hasLength(60));
  });

  test('two vaults have different keys, salts and device ids', () async {
    final a = await KeyHierarchy.create(_pw, kdf: _fast);
    final b = await KeyHierarchy.create(_pw, kdf: _fast);
    expect(
        await a.dataKey.extractBytes(), isNot(await b.dataKey.extractBytes()));
    expect(a.header.passwordSalt, isNot(b.header.passwordSalt));
    expect(a.header.deviceId, isNot(b.header.deviceId));
  });

  test('wrong password throws AuthFailure', () async {
    final v = await KeyHierarchy.create(_pw, kdf: _fast);
    await expectLater(
        KeyHierarchy.unlockWithPassword(v.header, 'wrong password'),
        throwsA(isA<AuthFailure>()));
  });

  test('password bytes are exact UTF-8 (no trimming, case sensitive)',
      () async {
    final v = await KeyHierarchy.create('pässwörd ✓ 1', kdf: _fast);
    await KeyHierarchy.unlockWithPassword(v.header, 'pässwörd ✓ 1');
    for (final bad in [
      'pässwörd ✓ 1 ',
      ' pässwörd ✓ 1',
      'PÄSSWÖRD ✓ 1',
    ]) {
      await expectLater(KeyHierarchy.unlockWithPassword(v.header, bad),
          throwsA(isA<AuthFailure>()),
          reason: bad);
    }
  });

  test('unlockWithRecoveryKey returns the same key, tolerant of format',
      () async {
    final v = await KeyHierarchy.create(_pw, kdf: _fast);
    final dk = await v.dataKey.extractBytes();
    expect(RecoveryKey.normalize(v.recoveryKey), hasLength(26));
    final k1 =
        await KeyHierarchy.unlockWithRecoveryKey(v.header, v.recoveryKey);
    expect(await k1.extractBytes(), dk);
    final sloppy = v.recoveryKey.toLowerCase().replaceAll('-', ' ');
    final k2 = await KeyHierarchy.unlockWithRecoveryKey(v.header, sloppy);
    expect(await k2.extractBytes(), dk);
  });

  test('wrong recovery key throws AuthFailure, malformed FormatException',
      () async {
    final v = await KeyHierarchy.create(_pw, kdf: _fast);
    await expectLater(
        KeyHierarchy.unlockWithRecoveryKey(v.header, RecoveryKey.generate()),
        throwsA(isA<AuthFailure>()));
    await expectLater(KeyHierarchy.unlockWithRecoveryKey(v.header, 'ABC'),
        throwsFormatException);
  });

  test('rewrapPassword: new works, old fails, old data still opens', () async {
    final v = await KeyHierarchy.create(_pw, hint: 'a hint', kdf: _fast);
    final sealed = await Aead.seal(v.dataKey, Uint8List.fromList([9, 8, 7]));
    final h2 = await KeyHierarchy.rewrapPassword(
        v.header, v.dataKey, 'a brand new password');
    expect(h2.kdf, _fast);
    expect(h2.deviceId, v.header.deviceId);
    expect(h2.hint, 'a hint');
    expect(h2.passwordSalt, isNot(v.header.passwordSalt));
    expect(h2.wrappedByRecovery, v.header.wrappedByRecovery);
    final k = await KeyHierarchy.unlockWithPassword(h2, 'a brand new password');
    expect(await Aead.open(k, sealed), [9, 8, 7]);
    await expectLater(KeyHierarchy.unlockWithPassword(h2, _pw),
        throwsA(isA<AuthFailure>()));
    // recovery key still works on the new header
    final kr = await KeyHierarchy.unlockWithRecoveryKey(h2, v.recoveryKey);
    expect(await kr.extractBytes(), await v.dataKey.extractBytes());
  });

  test('rewrapPassword validates the new password against the hint', () async {
    final v = await KeyHierarchy.create(_pw, hint: 'my dog Rex', kdf: _fast);
    await expectLater(
        KeyHierarchy.rewrapPassword(v.header, v.dataKey, 'short'),
        throwsArgumentError);
    await expectLater(
        KeyHierarchy.rewrapPassword(v.header, v.dataKey, 'my dog rex'),
        throwsArgumentError);
  });

  test('rotateRecoveryKey: old key fails, new works, data key unchanged',
      () async {
    final v = await KeyHierarchy.create(_pw, kdf: _fast);
    final sealed = await Aead.seal(v.dataKey, Uint8List.fromList([1, 2, 3]));
    final r = await KeyHierarchy.rotateRecoveryKey(v.header, v.dataKey);
    expect(r.recoveryKey, isNot(v.recoveryKey));
    await expectLater(
        KeyHierarchy.unlockWithRecoveryKey(r.header, v.recoveryKey),
        throwsA(isA<AuthFailure>()));
    final k = await KeyHierarchy.unlockWithRecoveryKey(r.header, r.recoveryKey);
    expect(await k.extractBytes(), await v.dataKey.extractBytes());
    expect(await Aead.open(k, sealed), [1, 2, 3]);
    // password wrap is untouched and still works
    expect(r.header.wrappedByPassword, v.header.wrappedByPassword);
    await KeyHierarchy.unlockWithPassword(r.header, _pw);
  });

  test('serialized header contains no secrets', () async {
    final v = await KeyHierarchy.create(_pw, hint: 'a hint', kdf: _fast);
    final r = await KeyHierarchy.rotateRecoveryKey(v.header, v.dataKey);
    final dk = await v.dataKey.extractBytes();
    for (final entry in [
      (v.header, v.recoveryKey),
      (r.header, r.recoveryKey),
    ]) {
      final json = jsonEncode(entry.$1.toJson());
      final rk = RecoveryKey.normalize(entry.$2);
      final rkBytes = RecoveryKey.toBytes(rk);
      for (final secret in [
        _pw,
        entry.$2,
        rk,
        base64Encode(dk),
        base64Url.encode(dk),
        _hex(dk),
        _hex(rkBytes),
        base64Encode(rkBytes),
      ]) {
        expect(json.contains(secret), isFalse, reason: secret);
      }
    }
  });

  test('validateNewPassword', () {
    expect(
        () => KeyHierarchy.validateNewPassword('short'), throwsArgumentError);
    expect(() => KeyHierarchy.validateNewPassword('1234567'),
        throwsArgumentError);
    KeyHierarchy.validateNewPassword('12345678');
    // Length counts characters (runes), not UTF-16 units: 4 emoji = 4.
    expect(() => KeyHierarchy.validateNewPassword('\u{1F600}' * 4),
        throwsArgumentError);
    KeyHierarchy.validateNewPassword('\u{1F600}' * 8);
    expect(
        () => KeyHierarchy.validateNewPassword('Sunshine99',
            hint: 'my SUNSHINE99 pw'),
        throwsArgumentError);
    KeyHierarchy.validateNewPassword('Sunshine99', hint: 'a bright thing');
    KeyHierarchy.validateNewPassword('Sunshine99', hint: null);
  });

  test('ArgumentError message does not contain the password', () {
    try {
      KeyHierarchy.validateNewPassword('Sunshine99', hint: 'Sunshine99');
      fail('should throw');
    } on ArgumentError catch (e) {
      expect(e.toString(), isNot(contains('Sunshine99')));
    }
  });

  test('blank hint is stored as null; create validates password and hint',
      () async {
    final v = await KeyHierarchy.create(_pw, hint: '   ', kdf: _fast);
    expect(v.header.hint, isNull);
    await expectLater(KeyHierarchy.create(_pw, hint: 'it is $_pw', kdf: _fast),
        throwsArgumentError);
    await expectLater(
        KeyHierarchy.create('short', kdf: _fast), throwsArgumentError);
  });

  test('tampered wrapped key throws AuthFailure', () async {
    final v = await KeyHierarchy.create(_pw, kdf: _fast);
    final w = Uint8List.fromList(v.header.wrappedByPassword)..[20] ^= 1;
    final bad = VaultHeader(
      version: v.header.version,
      deviceId: v.header.deviceId,
      kdf: v.header.kdf,
      passwordSalt: v.header.passwordSalt,
      wrappedByPassword: w,
      wrappedByRecovery: v.header.wrappedByRecovery,
    );
    await expectLater(KeyHierarchy.unlockWithPassword(bad, _pw),
        throwsA(isA<AuthFailure>()));
    final ok = await KeyHierarchy.unlockWithRecoveryKey(bad, v.recoveryKey);
    expect(await ok.extractBytes(), await v.dataKey.extractBytes());
  });
}

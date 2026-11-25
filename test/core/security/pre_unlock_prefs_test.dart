import 'dart:io';

import 'package:dockeeper/core/security/pre_unlock_prefs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  File prefsFile() => File('${dir.path}${Platform.pathSeparator}prefs.json');

  setUp(() => dir = Directory.systemTemp.createTempSync('prefs_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('missing file gives defaults', () {
    final p = PreUnlockPrefs.load(dir);
    expect(p.languageCode, isNull);
    expect(p.failedAttempts, 0);
    expect(p.lastFailureMs, isNull);
    expect(p.fingerprintEnabled, isFalse);
    expect(p.largeText, isFalse);
  });

  test('save then load round-trips', () async {
    await const PreUnlockPrefs(
      languageCode: 'tl',
      failedAttempts: 6,
      lastFailureMs: 1234,
      fingerprintEnabled: true,
      largeText: true,
    ).save(dir);
    final p = PreUnlockPrefs.load(dir);
    expect(p.fingerprintEnabled, isTrue);
    expect(p.languageCode, 'tl');
    expect(p.failedAttempts, 6);
    expect(p.lastFailureMs, 1234);
    expect(p.largeText, isTrue);
  });

  test('saved file holds only the five allowed fields', () async {
    await const PreUnlockPrefs(languageCode: 'en').save(dir);
    expect(
      prefsFile().readAsStringSync(),
      '{"languageCode":"en","failedAttempts":0,"lastFailureMs":null,'
      '"fingerprintEnabled":false,"largeText":false}',
    );
  });

  test('garbage and wrong shapes never throw', () {
    for (final text in ['', 'not json', '[1,2]', '"x"', '{', '\u0000\u0001']) {
      prefsFile().writeAsStringSync(text);
      final p = PreUnlockPrefs.load(dir);
      expect(p.languageCode, isNull, reason: text);
      expect(p.failedAttempts, 0, reason: text);
    }
  });

  test('a missing or non-bool fingerprint flag means off', () {
    for (final v in ['1', '"yes"', 'null', '0']) {
      prefsFile().writeAsStringSync('{"languageCode":"en","fingerprintEnabled":$v}');
      expect(PreUnlockPrefs.load(dir).fingerprintEnabled, isFalse, reason: v);
    }
    prefsFile().writeAsStringSync('{"fingerprintEnabled":true}');
    expect(PreUnlockPrefs.load(dir).fingerprintEnabled, isTrue);
  });

  test('copyWith changes only the fingerprint flag when asked', () {
    const p = PreUnlockPrefs(languageCode: 'tl', failedAttempts: 2);
    final q = p.copyWith(fingerprintEnabled: true);
    expect(q.fingerprintEnabled, isTrue);
    expect(q.languageCode, 'tl');
    expect(q.failedAttempts, 2);
    expect(q.copyWith(languageCode: 'en').fingerprintEnabled, isTrue);
  });

  test('invalid single values fall back per field', () {
    prefsFile().writeAsStringSync(
      '{"languageCode":"fr","failedAttempts":-3,"lastFailureMs":"x"}',
    );
    final p = PreUnlockPrefs.load(dir);
    expect(p.languageCode, isNull);
    expect(p.failedAttempts, 0);
    expect(p.lastFailureMs, isNull);
    prefsFile().writeAsStringSync(
      '{"languageCode":"en","failedAttempts":2.5,"lastFailureMs":9}',
    );
    final q = PreUnlockPrefs.load(dir);
    expect(q.languageCode, 'en');
    expect(q.failedAttempts, 0);
    expect(q.lastFailureMs, 9);
  });

  test('failedAttempts without lastFailureMs loads with null time', () {
    prefsFile().writeAsStringSync('{"failedAttempts":7}');
    final p = PreUnlockPrefs.load(dir);
    expect(p.failedAttempts, 7);
    expect(p.lastFailureMs, isNull);
  });

  test('copyWith can clear language and last failure', () {
    const p = PreUnlockPrefs(
      languageCode: 'en',
      failedAttempts: 2,
      lastFailureMs: 5,
    );
    final q = p.copyWith(clearLanguage: true, clearLastFailure: true);
    expect(q.languageCode, isNull);
    expect(q.lastFailureMs, isNull);
    expect(q.failedAttempts, 2);
    expect(p.copyWith(failedAttempts: 0).languageCode, 'en');
  });
}

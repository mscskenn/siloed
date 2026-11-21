import 'dart:async';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/crypto/kdf.dart';
import 'package:dockeeper/core/security/app_lock_controller.dart';
import 'package:dockeeper/core/security/biometric_unlock.dart';
import 'package:dockeeper/core/security/pre_unlock_prefs.dart';
import 'package:dockeeper/features/unlock/session_controller.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';

const _fast = KdfParams(1024, 1, 1);
const _pw = 'correct horse battery';

/// A fake whose removal fails, to prove the session still turns the flag off.
class _BrokenDisable extends FakeBiometricUnlock {
  @override
  Future<void> disable() async {
    disableCalls++;
    throw StateError('keystore says no');
  }
}

void main() {
  late Directory tmp;
  late Directory root;
  late int now;
  late AppLockController lock;
  late FakeBiometricUnlock bio;
  late SessionController s;

  SessionController build(FakeBiometricUnlock b, {AppLockController? l}) =>
      SessionController(
        root: root,
        cacheDir: Directory('${tmp.path}${Platform.pathSeparator}cache')
          ..createSync(),
        lock: l ?? lock,
        nowMs: () => now,
        kdf: _fast,
        runKdf: <T>(Future<T> Function() work) => work(),
        biometric: b,
      );

  Future<void> create() async {
    await s.createVault(
      _pw,
      hint: 'a hint',
      confirmRecoveryKey: (_) async => true,
    );
  }

  /// Creates the vault, turns fingerprint on, locks. Returns the data key bytes.
  Future<List<int>> createWithFingerprint() async {
    await create();
    final bytes = await s.dataKey!.extractBytes();
    await s.enableFingerprint(_pw);
    s.lock();
    return bytes;
  }

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('session_fp');
    root = Directory('${tmp.path}${Platform.pathSeparator}root')..createSync();
    now = 300 * 86400000;
    lock = AppLockController(nowMs: () => now, autoLockSeconds: () => 90);
    bio = FakeBiometricUnlock();
    s = build(bio);
  });

  tearDown(() {
    s.dispose();
    lock.dispose();
    tmp.deleteSync(recursive: true);
  });

  group('enableFingerprint', () {
    test('stores the data key and turns the flag on, in memory and on disk', () async {
      await create();
      expect(s.fingerprintEnabled, isFalse);
      await s.enableFingerprint(_pw);
      expect(s.fingerprintEnabled, isTrue);
      expect(bio.storedBytes, await s.dataKey!.extractBytes());
      expect(PreUnlockPrefs.load(root).fingerprintEnabled, isTrue);
      // A new session (app restart) reads the flag.
      final again = build(FakeBiometricUnlock(), l: AppLockController(
        nowMs: () => now,
        autoLockSeconds: () => 90,
      ));
      addTearDown(again.dispose);
      expect(again.fingerprintEnabled, isTrue);
    });

    test('a wrong master password is WrongSecret, stores nothing and is not counted', () async {
      await create();
      await expectLater(
        s.enableFingerprint('not the password'),
        throwsA(isA<WrongSecret>()),
      );
      expect(bio.enableCalls, 0);
      expect(bio.hasStoredKey, isFalse);
      expect(s.fingerprintEnabled, isFalse);
      expect(PreUnlockPrefs.load(root).fingerprintEnabled, isFalse);
      expect(lock.failedAttempts, 0);
    });

    test('needs an unlocked session', () async {
      await create();
      s.lock();
      await expectLater(s.enableFingerprint(_pw), throwsStateError);
      expect(bio.enableCalls, 0);
    });

    test('no fingerprint enrolled: the error reaches the caller, flag stays off', () async {
      await create();
      bio.enableError = const FingerprintNotSetUp();
      await expectLater(
        s.enableFingerprint(_pw),
        throwsA(isA<FingerprintNotSetUp>()),
      );
      expect(s.fingerprintEnabled, isFalse);
      expect(bio.hasStoredKey, isFalse);
      expect(PreUnlockPrefs.load(root).fingerprintEnabled, isFalse);
    });

    test('a cancelled prompt leaves the flag off', () async {
      await create();
      bio.enableError = const FingerprintCancelled();
      await expectLater(
        s.enableFingerprint(_pw),
        throwsA(isA<FingerprintCancelled>()),
      );
      expect(s.fingerprintEnabled, isFalse);
    });

    test('locking while the prompt is open leaves no flag and no stored key', () async {
      await create();
      final gate = Completer<void>();
      bio.enableGate = gate.future;
      final running = s.enableFingerprint(_pw);
      // Let the password check finish and the prompt "open".
      while (bio.enableCalls == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      s.lock();
      gate.complete();
      await running; // returns normally
      expect(s.fingerprintEnabled, isFalse);
      expect(bio.hasStoredKey, isFalse, reason: 'the stored key was removed');
      expect(PreUnlockPrefs.load(root).fingerprintEnabled, isFalse);
      expect(s.isUnlocked, isFalse);
    });

    test('a second call while one runs is SessionBusy', () async {
      await create();
      final gate = Completer<void>();
      bio.enableGate = gate.future;
      final first = s.enableFingerprint(_pw);
      await expectLater(s.enableFingerprint(_pw), throwsA(isA<SessionBusy>()));
      gate.complete();
      await first;
      expect(s.fingerprintEnabled, isTrue);
    });
  });

  group('disableFingerprint', () {
    test('removes the key and the flag, no password needed', () async {
      await create();
      await s.enableFingerprint(_pw);
      await s.disableFingerprint();
      expect(s.fingerprintEnabled, isFalse);
      expect(bio.hasStoredKey, isFalse);
      expect(PreUnlockPrefs.load(root).fingerprintEnabled, isFalse);
    });

    test('never throws, also with nothing stored or a failing store', () async {
      final saved = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {}; // keep output clean
      addTearDown(() => debugPrint = saved);
      await create();
      await s.disableFingerprint(); // nothing stored
      final broken = _BrokenDisable();
      final s2 = build(broken, l: AppLockController(
        nowMs: () => now,
        autoLockSeconds: () => 90,
      ));
      addTearDown(s2.dispose);
      await s2.unlock(_pw);
      await s2.enableFingerprint(_pw);
      expect(s2.fingerprintEnabled, isTrue);
      await s2.disableFingerprint();
      expect(s2.fingerprintEnabled, isFalse);
    });
  });

  group('unlockWithFingerprint', () {
    test('the stored key opens the vault, as a fingerprint session', () async {
      await createWithFingerprint();
      await s.unlockWithFingerprint();
      expect(s.isUnlocked, isTrue);
      expect(bio.unlockCalls, 1);
      // A fingerprint session may set a new password without the old one.
      await s.resetPasswordUnlocked('a brand new password');
    });

    test('cancel stays locked, keeps the flag and returns normally', () async {
      await createWithFingerprint();
      bio.scriptedUnlocks.add(null);
      await s.unlockWithFingerprint();
      expect(s.isUnlocked, isFalse);
      expect(s.fingerprintEnabled, isTrue);
      expect(s.fingerprintWasTurnedOff, isFalse);
      expect(bio.hasStoredKey, isTrue);
    });

    test('cancel and a gone key leave the wrong-password counters alone', () async {
      await createWithFingerprint();
      for (var i = 0; i < 5; i++) {
        await expectLater(s.unlock('wrong $i'), throwsA(isA<WrongSecret>()));
      }
      final failed = lock.failedAttempts;
      final last = lock.lastFailureMs;
      expect(failed, 5);
      bio.scriptedUnlocks.addAll([null, const FingerprintKeyGone()]);
      await s.unlockWithFingerprint();
      expect(lock.failedAttempts, failed);
      // Key gone also leaves the counters alone.
      await s.unlockWithFingerprint();
      expect(lock.failedAttempts, failed);
      expect(lock.lastFailureMs, last);
      expect(PreUnlockPrefs.load(root).failedAttempts, failed);
    });

    test('a stale key (wrong for this vault) leaves the counters alone', () async {
      await createWithFingerprint();
      for (var i = 0; i < 3; i++) {
        await expectLater(s.unlock('wrong $i'), throwsA(isA<WrongSecret>()));
      }
      bio.scriptedUnlocks.add(SecretKey(List<int>.filled(32, 9)));
      await s.unlockWithFingerprint();
      expect(lock.failedAttempts, 3);
      expect(PreUnlockPrefs.load(root).failedAttempts, 3);
    });

    test('a fingerprint success resets the wrong-password counters, in memory and in prefs', () async {
      await createWithFingerprint();
      for (var i = 0; i < 4; i++) {
        await expectLater(s.unlock('wrong $i'), throwsA(isA<WrongSecret>()));
      }
      expect(lock.failedAttempts, 4);
      expect(PreUnlockPrefs.load(root).failedAttempts, 4);
      await s.unlockWithFingerprint();
      expect(s.isUnlocked, isTrue);
      expect(lock.failedAttempts, 0);
      expect(lock.lastFailureMs, isNull);
      expect(PreUnlockPrefs.load(root).failedAttempts, 0);
      expect(PreUnlockPrefs.load(root).lastFailureMs, isNull);
    });

    test('is not throttled: works during the wrong-password wait', () async {
      await createWithFingerprint();
      for (var i = 0; i < 5; i++) {
        await expectLater(s.unlock('wrong $i'), throwsA(anything));
      }
      expect(lock.msUntilNextAttempt(), greaterThan(0));
      await s.unlockWithFingerprint();
      expect(s.isUnlocked, isTrue);
      expect(lock.failedAttempts, 0, reason: 'success resets them');
      expect(lock.msUntilNextAttempt(), 0);
    });

    test('FingerprintKeyGone turns it off, sets the notice flag, stays locked', () async {
      await createWithFingerprint();
      bio.scriptedUnlocks.add(const FingerprintKeyGone());
      var notified = 0;
      s.addListener(() => notified++);
      await s.unlockWithFingerprint();
      expect(s.isUnlocked, isFalse);
      expect(s.fingerprintEnabled, isFalse);
      expect(s.fingerprintWasTurnedOff, isTrue);
      expect(bio.hasStoredKey, isFalse);
      expect(PreUnlockPrefs.load(root).fingerprintEnabled, isFalse);
      expect(notified, greaterThan(0));
      // The password still works and clears the notice flag.
      await s.unlock(_pw);
      expect(s.isUnlocked, isTrue);
      expect(s.fingerprintWasTurnedOff, isFalse);
    });

    test('a stored key that no longer opens this vault is handled the same way', () async {
      await createWithFingerprint();
      bio.scriptedUnlocks.add(SecretKey(List<int>.filled(32, 9)));
      await s.unlockWithFingerprint();
      expect(s.isUnlocked, isFalse);
      expect(s.fingerprintEnabled, isFalse);
      expect(s.fingerprintWasTurnedOff, isTrue);
      expect(bio.hasStoredKey, isFalse);
      expect(lock.failedAttempts, 0);
    });

    test('a second call while the prompt is open is SessionBusy', () async {
      await createWithFingerprint();
      final gate = Completer<void>();
      bio.unlockGate = gate.future;
      final first = s.unlockWithFingerprint();
      await expectLater(s.unlockWithFingerprint(), throwsA(isA<SessionBusy>()));
      gate.complete();
      await first;
      expect(s.isUnlocked, isTrue);
      expect(bio.unlockCalls, 1);
    });

    test('a lock during the prompt keeps the vault shut', () async {
      await createWithFingerprint();
      final gate = Completer<void>();
      bio.unlockGate = gate.future;
      final running = s.unlockWithFingerprint();
      s.lock(); // e.g. the app was closed while the prompt was open
      gate.complete();
      await running;
      expect(s.isUnlocked, isFalse);
    });
  });

  group('disableFingerprint is serialized', () {
    test('a disable during the enable prompt runs after it', () async {
      await create();
      final gate = Completer<void>();
      bio.enableGate = gate.future;
      final enabling = s.enableFingerprint(_pw);
      while (bio.enableCalls == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      final disabling = s.disableFingerprint();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      gate.complete();
      await enabling;
      await disabling;
      expect(s.fingerprintEnabled, isFalse);
      expect(bio.hasStoredKey, isFalse);
      expect(PreUnlockPrefs.load(root).fingerprintEnabled, isFalse);
    }, timeout: const Timeout(Duration(seconds: 20)));

    test('the key-gone path inside unlockWithFingerprint does not hang', () async {
      await createWithFingerprint();
      bio.scriptedUnlocks.add(const FingerprintKeyGone());
      await s.unlockWithFingerprint();
      expect(s.fingerprintEnabled, isFalse);
      expect(s.fingerprintWasTurnedOff, isTrue);
    }, timeout: const Timeout(Duration(seconds: 20)));
  });

  test('fingerprintAvailable asks the biometric layer', () async {
    expect(await s.fingerprintAvailable(), isTrue);
    bio.available = false;
    expect(await s.fingerprintAvailable(), isFalse);
  });

  test('the fingerprint key is never written to prefs.json or the vault folder', () async {
    final bytes = await createWithFingerprint();
    final text = File('${root.path}${Platform.pathSeparator}prefs.json')
        .readAsStringSync();
    expect(text.contains('fingerprintEnabled'), isTrue);
    for (final entity in root.listSync(recursive: true)) {
      if (entity is! File) continue;
      final data = entity.readAsBytesSync();
      expect(_contains(data, bytes), isFalse, reason: entity.path);
    }
  });

  group('one serialized prefs writer', () {
    test('overlapping language, fingerprint and counter writes end with the latest state', () async {
      await create();
      await s.enableFingerprint(_pw);
      final writes = <Future<void>>[
        s.setLanguage('tl'),
        s.disableFingerprint(),
        s.setLanguage('en'),
        s.setLanguage('tl'),
      ];
      await Future.wait(writes);
      final p = PreUnlockPrefs.load(root);
      expect(p.languageCode, 'tl');
      expect(p.fingerprintEnabled, isFalse);
      expect(p.languageCode, s.prefs.languageCode);
      expect(p.fingerprintEnabled, s.prefs.fingerprintEnabled);
    });

    test('a wrong password during a language write keeps both changes', () async {
      await create();
      s.lock();
      final a = s.setLanguage('tl');
      final b = s.unlock('wrong').then((_) {}, onError: (_) {});
      await Future.wait([a, b]);
      final p = PreUnlockPrefs.load(root);
      expect(p.languageCode, 'tl');
      expect(p.failedAttempts, 1);
    });
  });
}

bool _contains(List<int> data, List<int> needle) {
  for (var i = 0; i + needle.length <= data.length; i++) {
    var ok = true;
    for (var j = 0; j < needle.length; j++) {
      if (data[i + j] != needle[j]) {
        ok = false;
        break;
      }
    }
    if (ok) return true;
  }
  return false;
}

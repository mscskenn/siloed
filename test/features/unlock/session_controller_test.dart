import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/crypto/kdf.dart';
import 'package:dockeeper/core/security/app_lock_controller.dart';
import 'package:dockeeper/core/security/biometric_unlock.dart';
import 'package:dockeeper/core/security/pre_unlock_prefs.dart';
import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/domain/settings_repository.dart';
import 'package:dockeeper/features/unlock/session_controller.dart';
import 'package:flutter/foundation.dart' show debugPrint, DebugPrintCallback;
import 'package:flutter_test/flutter_test.dart';

import '../../domain/helpers.dart';
import '../import/import_fakes.dart';

const _fast = KdfParams(1024, 1, 1);
const _pw = 'correct horse battery';
const _dayMs = 86400000;

void main() {
  late Directory tmp;
  late Directory root;
  late Directory cache;
  late int now;
  late int kdfRuns;
  late AppLockController lock;
  late SessionController s;

  Future<T> countingRunner<T>(Future<T> Function() work) {
    kdfRuns++;
    return work();
  }

  AppLockController newLock() =>
      AppLockController(nowMs: () => now, autoLockSeconds: () => 90);

  SessionController newSession({KdfRunner? runner, AppLockController? l}) =>
      SessionController(
        root: root,
        cacheDir: cache,
        lock: l ?? lock,
        nowMs: () => now,
        kdf: _fast,
        biometric: FakeBiometricUnlock(),
        runKdf: runner ?? countingRunner,
        // Unlock now queues unprocessed documents; these tests are not about
        // processing, so the queue only records.
        queueFactory: (v, d) => RecordingQueue(v, d),
      );

  File file(String name) => File('${root.path}${Platform.pathSeparator}$name');

  Future<String> create({String? hint, String pw = _pw}) async {
    late String key;
    final ok = await s.createVault(
      pw,
      hint: hint,
      confirmRecoveryKey: (k) async {
        key = k;
        return true;
      },
    );
    expect(ok, isTrue);
    return key;
  }

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('session_test');
    root = Directory('${tmp.path}${Platform.pathSeparator}root')..createSync();
    cache = Directory('${tmp.path}${Platform.pathSeparator}cache')
      ..createSync();
    now = 300 * _dayMs;
    kdfRuns = 0;
    lock = newLock();
    s = newSession();
  });

  tearDown(() {
    s.dispose();
    tmp.deleteSync(recursive: true);
  });

  group('createVault', () {
    test('confirm=false writes nothing and returns false', () async {
      final ok = await s.createVault(
        _pw,
        confirmRecoveryKey: (k) async => false,
      );
      expect(ok, isFalse);
      expect(root.listSync(), isEmpty);
      expect(s.hasVault, isFalse);
      expect(s.isUnlocked, isFalse);
      expect(lock.state, LockState.locked);
    });

    test('a new attempt shows a new recovery key', () async {
      final keys = <String>[];
      for (var i = 0; i < 2; i++) {
        await s.createVault(
          _pw,
          confirmRecoveryKey: (k) async {
            keys.add(k);
            return false;
          },
        );
      }
      expect(keys[0], isNot(keys[1]));
    });

    test(
      'confirm=true writes header, saves default settings, unlocks',
      () async {
        final key = await create(hint: 'my hint');
        expect(key, isNotEmpty);
        expect(s.hasVault, isTrue);
        expect(s.isUnlocked, isTrue);
        expect(s.vault, isNotNull);
        expect(s.dataKey, isNotNull);
        expect(lock.state, LockState.unlocked);
        expect(s.hint, 'my hint');
        final settings = await SettingsRepository(s.vault!).load();
        expect(settings.autoLockSeconds, AppSettings().autoLockSeconds);
        // the settings record really is stored (not just defaulted)
        expect(
          await s.vault!.records.get(SettingsRepository.recordId),
          isNotNull,
        );
      },
    );

    test('hint is null when none was given', () async {
      await create();
      expect(s.hint, isNull);
    });

    test('plain files: no password, key or recovery key on disk', () async {
      final key = await create(hint: 'pet name');
      final header = file('vault.json').readAsStringSync();
      expect(header, isNot(contains(_pw)));
      expect(header, isNot(contains(key)));
      final keyB64 = base64Encode(await s.dataKey!.extractBytes());
      expect(header, isNot(contains(keyB64)));
      expect(file('prefs.json').existsSync(), isFalse);
    });

    test('existing vault: StateError, nothing changes', () async {
      await create();
      final before = file('vault.json').readAsStringSync();
      s.lock();
      await expectLater(
        s.createVault(
          'another password',
          confirmRecoveryKey: (k) async => true,
        ),
        throwsStateError,
      );
      expect(file('vault.json').readAsStringSync(), before);
    });

    test('short password and hint containing it throw ArgumentError', () async {
      await expectLater(
        s.createVault('short', confirmRecoveryKey: (k) async => true),
        throwsArgumentError,
      );
      await expectLater(
        s.createVault(
          _pw,
          hint: 'it is $_pw',
          confirmRecoveryKey: (k) async => true,
        ),
        throwsArgumentError,
      );
      expect(s.hasVault, isFalse);
    });
  });

  group('unlock', () {
    setUp(() async {
      await create();
      s.lock();
    });

    test('correct password unlocks', () async {
      await s.unlock(_pw);
      expect(s.isUnlocked, isTrue);
      expect(lock.state, LockState.unlocked);
      expect(
        await s.vault!.records.get(SettingsRepository.recordId),
        isNotNull,
      );
    });

    test(
      'wrong password: WrongSecret, counted and persisted in prefs.json',
      () async {
        await expectLater(
          s.unlock('wrong password!'),
          throwsA(isA<WrongSecret>()),
        );
        expect(s.isUnlocked, isFalse);
        expect(lock.failedAttempts, 1);
        final p = PreUnlockPrefs.load(root);
        expect(p.failedAttempts, 1);
        expect(p.lastFailureMs, now);
        expect(s.prefs.failedAttempts, 1);
      },
    );

    test(
      '5th wrong attempt: next unlock throws TooManyAttempts without KDF',
      () async {
        for (var i = 0; i < 5; i++) {
          await expectLater(
            s.unlock('wrong password!'),
            throwsA(isA<WrongSecret>()),
          );
        }
        final runsBefore = kdfRuns;
        await expectLater(
          s.unlock(_pw),
          throwsA(
            isA<TooManyAttempts>().having((e) => e.msLeft, 'msLeft', 30000),
          ),
        );
        expect(kdfRuns, runsBefore);
        expect(lock.failedAttempts, 5);
        now += 30000;
        await s.unlock(_pw);
        expect(s.isUnlocked, isTrue);
      },
    );

    test('correct password resets counters in lock and prefs', () async {
      await expectLater(
        s.unlock('wrong password!'),
        throwsA(isA<WrongSecret>()),
      );
      await s.unlock(_pw);
      expect(lock.failedAttempts, 0);
      final p = PreUnlockPrefs.load(root);
      expect(p.failedAttempts, 0);
      expect(p.lastFailureMs, isNull);
    });

    test('non-auth failure propagates and is not counted', () async {
      file('vault.json').writeAsStringSync('{broken');
      await expectLater(s.unlock(_pw), throwsA(isA<FormatException>()));
      expect(lock.failedAttempts, 0);
      expect(PreUnlockPrefs.load(root).failedAttempts, 0);
    });

    test('notifies listeners on unlock and on lock', () async {
      var n = 0;
      s.addListener(() => n++);
      await s.unlock(_pw);
      expect(n, greaterThan(0));
      final after = n;
      s.lock();
      expect(n, greaterThan(after));
    });
  });

  group('recovery key', () {
    late String key;
    setUp(() async {
      key = await create();
      s.lock();
    });

    test('exact display form unlocks', () async {
      await s.unlockWithRecoveryKey(key);
      expect(s.isUnlocked, isTrue);
    });

    test('lowercase, dashes and spaces are accepted', () async {
      final messy = key.toLowerCase().replaceAll('-', ' - ');
      await s.unlockWithRecoveryKey(' $messy ');
      expect(s.isUnlocked, isTrue);
      s.lock();
      await s.unlockWithRecoveryKey(key.replaceAll('-', '').toLowerCase());
      expect(s.isUnlocked, isTrue);
    });

    test('malformed key: MalformedRecoveryKey and not counted', () async {
      await expectLater(
        s.unlockWithRecoveryKey('abc'),
        throwsA(isA<MalformedRecoveryKey>()),
      );
      expect(lock.failedAttempts, 0);
      expect(file('prefs.json').existsSync(), isFalse);
    });

    test('wrong but well-formed key: WrongSecret and counted', () async {
      // Flip the last character to another valid one from the same key.
      final chars = key.split('');
      final i = chars.lastIndexWhere((c) => c != '-');
      final original = chars[i];
      var other = original == 'A' ? 'B' : 'A';
      chars[i] = other;
      await expectLater(
        s.unlockWithRecoveryKey(chars.join()),
        throwsA(isA<WrongSecret>()),
      );
      expect(lock.failedAttempts, 1);
      expect(PreUnlockPrefs.load(root).failedAttempts, 1);
    });

    test('throttled after 5 wrong attempts', () async {
      final chars = key.split('');
      final i = chars.lastIndexWhere((c) => c != '-');
      chars[i] = chars[i] == 'A' ? 'B' : 'A';
      final wrong = chars.join();
      for (var k = 0; k < 5; k++) {
        await expectLater(
          s.unlockWithRecoveryKey(wrong),
          throwsA(isA<WrongSecret>()),
        );
      }
      await expectLater(
        s.unlockWithRecoveryKey(key),
        throwsA(isA<TooManyAttempts>()),
      );
    });
  });

  group('unlockWithDataKey', () {
    test(
      'right key unlocks; wrong key is WrongSecret and not counted',
      () async {
        await create();
        final good = s.dataKey!;
        s.lock();
        final other = SessionController(
          root: root,
          cacheDir: cache,
          lock: lock,
          nowMs: () => now,
          kdf: _fast,
          biometric: FakeBiometricUnlock(),
          runKdf: countingRunner,
        );
        addTearDown(other.dispose);
        await expectLater(
          other.unlockWithDataKey(_someOtherKey()),
          throwsA(isA<WrongSecret>()),
        );
        expect(lock.failedAttempts, 0);
        expect(other.isUnlocked, isFalse);
        await other.unlockWithDataKey(good);
        expect(other.isUnlocked, isTrue);
        expect(lock.state, LockState.unlocked);
      },
    );
  });

  group('password changes', () {
    test('changePassword requires unlocked', () async {
      await create();
      s.lock();
      await expectLater(
        s.changePassword(_pw, 'a brand new password'),
        throwsStateError,
      );
      await expectLater(
        s.resetPasswordUnlocked('a brand new password'),
        throwsStateError,
      );
      await expectLater(s.newRecoveryKey(_pw), throwsStateError);
    });

    test(
      'wrong current password rejected, not counted, header unchanged',
      () async {
        await create();
        final before = file('vault.json').readAsStringSync();
        await expectLater(
          s.changePassword('not the password', 'a brand new password'),
          throwsA(isA<WrongSecret>()),
        );
        expect(lock.failedAttempts, 0);
        expect(file('vault.json').readAsStringSync(), before);
        expect(s.isUnlocked, isTrue);
      },
    );

    test(
      'right current password: new one unlocks after lock, old one fails',
      () async {
        await create();
        await s.changePassword(_pw, 'a brand new password');
        s.lock();
        await expectLater(s.unlock(_pw), throwsA(isA<WrongSecret>()));
        await s.unlock('a brand new password');
        expect(s.isUnlocked, isTrue);
      },
    );

    test('weak new password: ArgumentError, header unchanged', () async {
      await create();
      final before = file('vault.json').readAsStringSync();
      await expectLater(s.changePassword(_pw, 'short'), throwsArgumentError);
      expect(file('vault.json').readAsStringSync(), before);
    });

    test(
      'resetPasswordUnlocked after recovery key sets a working password',
      () async {
        final key = await create();
        s.lock();
        await s.unlockWithRecoveryKey(key);
        await s.resetPasswordUnlocked('reset password 123');
        s.lock();
        await expectLater(s.unlock(_pw), throwsA(isA<WrongSecret>()));
        await s.unlock('reset password 123');
        expect(s.isUnlocked, isTrue);
      },
    );

    test(
      'newRecoveryKey: old key fails, new key works, wrong password rejected',
      () async {
        final oldKey = await create();
        await expectLater(
          s.newRecoveryKey('nope nope nope'),
          throwsA(isA<WrongSecret>()),
        );
        final newKey = await s.newRecoveryKey(_pw);
        expect(newKey, isNot(oldKey));
        s.lock();
        await expectLater(
          s.unlockWithRecoveryKey(oldKey),
          throwsA(isA<WrongSecret>()),
        );
        now += 10 * 60 * 1000;
        await s.unlockWithRecoveryKey(newKey);
        expect(s.isUnlocked, isTrue);
        // password still works as well
        s.lock();
        await s.unlock(_pw);
        expect(s.isUnlocked, isTrue);
      },
    );
  });

  group('lock', () {
    test('lock() drops key and vault and locks the controller', () async {
      await create();
      s.lock();
      expect(s.vault, isNull);
      expect(s.dataKey, isNull);
      expect(s.isUnlocked, isFalse);
      expect(lock.state, LockState.locked);
    });

    test('auto-lock from AppLockController drops the key', () async {
      await create();
      var notified = 0;
      s.addListener(() => notified++);
      now += 91 * 1000;
      lock.checkIdle();
      expect(lock.state, LockState.locked);
      expect(s.dataKey, isNull);
      expect(s.vault, isNull);
      expect(notified, 1);
    });

    test('after dispose the controller no longer follows the lock', () async {
      await create();
      s.dispose();
      lock.lock();
      expect(s.dataKey, isNotNull);
      s = newSession(); // tearDown disposes this one
    });
  });

  group('language and restart', () {
    test('setLanguage saves prefs and notifies', () async {
      var n = 0;
      s.addListener(() => n++);
      await s.setLanguage('tl');
      expect(s.prefs.languageCode, 'tl');
      expect(PreUnlockPrefs.load(root).languageCode, 'tl');
      expect(n, 1);
      await s.setLanguage(null);
      expect(PreUnlockPrefs.load(root).languageCode, isNull);
    });

    test('a new controller loads saved prefs', () async {
      await s.setLanguage('en');
      final s2 = newSession();
      addTearDown(s2.dispose);
      expect(s2.prefs.languageCode, 'en');
    });

    test('restoreLockController keeps the delay across a restart', () async {
      await create();
      s.lock();
      for (var i = 0; i < 5; i++) {
        await expectLater(
          s.unlock('wrong password!'),
          throwsA(isA<WrongSecret>()),
        );
      }
      // "restart": new lock controller built from the saved prefs.
      now += 10000;
      final restored = SessionController.restoreLockController(
        PreUnlockPrefs.load(root),
        nowMs: () => now,
        autoLockSeconds: () => 90,
      );
      expect(restored.failedAttempts, 5);
      expect(restored.msUntilNextAttempt(), 20000);
      final s2 = newSession(l: restored);
      addTearDown(s2.dispose);
      await expectLater(s2.unlock(_pw), throwsA(isA<TooManyAttempts>()));
    });

    test(
      'restoreLockController: attempts without a time start the delay now',
      () {
        final c = SessionController.restoreLockController(
          const PreUnlockPrefs(failedAttempts: 5),
          nowMs: () => now,
          autoLockSeconds: () => 90,
        );
        expect(c.msUntilNextAttempt(), 30000);
        final fresh = SessionController.restoreLockController(
          const PreUnlockPrefs(),
          nowMs: () => now,
          autoLockSeconds: () => 90,
        );
        expect(fresh.msUntilNextAttempt(), 0);
        expect(fresh.lastFailureMs, isNull);
      },
    );
  });

  group('housekeeping after unlock', () {
    late List<String> ids;
    late DebugPrintCallback savedPrint;
    late List<String> logs;

    setUp(() {
      savedPrint = debugPrint;
      logs = [];
      debugPrint = (String? m, {int? wrapWidth}) => logs.add(m ?? '');
    });
    tearDown(() => debugPrint = savedPrint);

    Future<void> seed() async {
      await create();
      final v = s.vault!;
      final repo = DocumentRepository(v, nowMs: () => now);
      final oldTrashBlob = await v.blobs.put(utf8.encode('old trash'));
      final recentTrashBlob = await v.blobs.put(utf8.encode('recent trash'));
      final liveBlob = await v.blobs.put(utf8.encode('live'));
      final orphanOld = await v.blobs.put(utf8.encode('orphan old'));
      final orphanNew = await v.blobs.put(utf8.encode('orphan new'));
      DocPage page(String b) =>
          DocPage(originalBlobId: b, originalMime: 'image/jpeg');
      await repo.save(
        sampleDoc(
          'oldtrash',
          pages: [page(oldTrashBlob)],
          deletedAtMs: now - 31 * _dayMs,
        ),
      );
      await repo.save(
        sampleDoc(
          'recenttrash',
          pages: [page(recentTrashBlob)],
          deletedAtMs: now - 10 * _dayMs,
        ),
      );
      await repo.save(sampleDoc('live', pages: [page(liveBlob)]));
      await repo.save(sampleDoc('oldtomb', pages: [page(liveBlob)]));
      await v.records.tombstone(
        'oldtomb',
        nowMs: now - 91 * _dayMs,
        deviceId: 'dev-test',
      );
      await repo.save(sampleDoc('newtomb', pages: [page(liveBlob)]));
      await v.records.tombstone(
        'newtomb',
        nowMs: now - 5 * _dayMs,
        deviceId: 'dev-test',
      );
      // age the old orphan on disk (real file time; Vault compares to real now)
      final blobFile = File(
        '${root.path}${Platform.pathSeparator}blobs${Platform.pathSeparator}$orphanOld',
      );
      blobFile.setLastModifiedSync(
        DateTime.now().subtract(const Duration(hours: 3)),
      );
      ids = [oldTrashBlob, recentTrashBlob, liveBlob, orphanOld, orphanNew];
    }

    test(
      'purges old trash, old tombstones, orphans and cache images',
      () async {
        await seed();
        s.lock();
        File('${cache.path}${Platform.pathSeparator}a.JPG')
            .writeAsStringSync('x');
        File('${cache.path}${Platform.pathSeparator}b.pdf')
            .writeAsStringSync('x');
        File('${cache.path}${Platform.pathSeparator}notes.txt')
            .writeAsStringSync('keep');
        File('${cache.path}${Platform.pathSeparator}noext')
            .writeAsStringSync('keep');
        final sub = Directory('${cache.path}${Platform.pathSeparator}sub')
          ..createSync();
        File('${sub.path}${Platform.pathSeparator}c.png')
            .writeAsStringSync('x');

        await s.unlock(_pw);

        final v = s.vault!;
        final records = {for (final r in await v.records.all()) r.id: r};
        // (a) trash older than 30 days: tombstoned; recent trash stays
        expect(records['oldtrash']?.deletedAtMs, now);
        expect(records['recenttrash']?.deletedAtMs, isNull);
        // (b) 91-day tombstone gone, 5-day tombstone stays
        expect(records.containsKey('oldtomb'), isFalse);
        expect(records.containsKey('newtomb'), isTrue);
        // (c) blobs
        final blobIds = (await v.blobs.listIds()).toSet();
        expect(blobIds.contains(ids[0]), isFalse, reason: 'purged doc blob');
        expect(
          blobIds.contains(ids[1]),
          isTrue,
          reason: 'blob of a doc still in trash is kept',
        );
        expect(blobIds.contains(ids[2]), isTrue);
        expect(blobIds.contains(ids[3]), isFalse, reason: 'old orphan');
        expect(blobIds.contains(ids[4]), isTrue, reason: 'fresh orphan kept');
        // (d) cache
        String c(String n) => '${cache.path}${Platform.pathSeparator}$n';
        expect(File(c('a.JPG')).existsSync(), isFalse);
        expect(File(c('b.pdf')).existsSync(), isFalse);
        expect(
          File(c('sub${Platform.pathSeparator}c.png')).existsSync(),
          isFalse,
        );
        expect(File(c('notes.txt')).existsSync(), isTrue);
        expect(File(c('noext')).existsSync(), isTrue);
      },
    );

    test('runs on recovery-key and data-key unlock too', () async {
      await seed();
      final key = s.dataKey!;
      s.lock();
      await s.unlockWithDataKey(key);
      expect((await s.vault!.blobs.listIds()).contains(ids[3]), isFalse);
    });

    test('runs before the session reports unlocked', () async {
      await seed();
      s.lock();
      final unlockedDuring = <bool>[];
      final cacheGoneWhenUnlocked = <bool>[];
      s.addListener(() => unlockedDuring.add(s.isUnlocked));
      File('${cache.path}${Platform.pathSeparator}z.jpg')
          .writeAsStringSync('x');
      lock.addListener(() {
        if (lock.state == LockState.unlocked) {
          cacheGoneWhenUnlocked.add(
            File('${cache.path}${Platform.pathSeparator}z.jpg').existsSync(),
          );
        }
      });
      await s.unlock(_pw);
      expect(unlockedDuring, [true]);
      expect(cacheGoneWhenUnlocked, [false]);
    });

    test('a failing step never blocks the unlock', () async {
      await create();
      // a corrupt record makes loadAll throw in purge and orphan steps
      final recordsDir = Directory(
        '${root.path}${Platform.pathSeparator}records',
      );
      final victim = recordsDir.listSync().whereType<File>().first;
      victim.writeAsBytesSync(List.filled(64, 7));
      s.lock();
      // settings record is the only one: corrupt data key check is not part of
      // unlock(), so the unlock itself succeeds.
      await s.unlock(_pw);
      expect(s.isUnlocked, isTrue);
    });

    test('a failing step does not stop the later steps', () async {
      await create();
      s.lock();
      // loadAll throws for the garbage record; the cache step still runs.
      final recordsDir = Directory(
        '${root.path}${Platform.pathSeparator}records',
      );
      File('${recordsDir.path}${Platform.pathSeparator}garbage')
          .writeAsBytesSync(List.filled(64, 7));
      File('${cache.path}${Platform.pathSeparator}q.jpg')
          .writeAsStringSync('x');
      await s.unlock(_pw);
      expect(s.isUnlocked, isTrue);
      expect(
        File('${cache.path}${Platform.pathSeparator}q.jpg').existsSync(),
        isFalse,
      );
      expect(logs, isNotEmpty);
      expect(
        logs.every((l) => l.contains('AuthFailure') && !l.contains(_pw)),
        isTrue,
      );
    });

    test('missing cache directory is fine', () async {
      await create();
      s.lock();
      cache.deleteSync(recursive: true);
      await s.unlock(_pw);
      expect(s.isUnlocked, isTrue);
    });
  });

  group('fix round 1', () {
    var gate = Completer<void>();

    Future<T> gatedRunner<T>(Future<T> Function() work) async {
      kdfRuns++;
      await gate.future;
      return work();
    }

    Future<void> pump() => Future<void>.delayed(Duration.zero);

    setUp(() => gate = Completer<void>());

    test(
      'parallel wrong unlocks: KDF runs once, second is SessionBusy',
      () async {
        await create();
        s.lock();
        for (var i = 0; i < 4; i++) {
          await expectLater(
            s.unlock('wrong password!'),
            throwsA(isA<WrongSecret>()),
          );
        }
        final s2 = newSession(runner: gatedRunner);
        addTearDown(s2.dispose);
        kdfRuns = 0;
        final first = expectLater(
          s2.unlock('wrong password!'),
          throwsA(isA<WrongSecret>()),
        );
        await pump();
        await expectLater(
          s2.unlock('wrong password!'),
          throwsA(isA<SessionBusy>()),
        );
        await expectLater(
          s2.unlockWithRecoveryKey('abc'),
          throwsA(isA<SessionBusy>()),
        );
        gate.complete();
        await first;
        expect(kdfRuns, 1);
        expect(lock.failedAttempts, 5);
        // free again afterwards: now throttled, not busy
        await expectLater(s2.unlock(_pw), throwsA(isA<TooManyAttempts>()));
      },
    );

    test('every session call is single-flight', () async {
      await create();
      final dk = s.dataKey!;
      s.lock();
      final s2 = newSession(runner: gatedRunner);
      addTearDown(s2.dispose);
      gate.complete();
      await s2.unlock(_pw);
      gate = Completer<void>();
      final first = s2.changePassword(_pw, 'a brand new password');
      await pump();
      await expectLater(s2.newRecoveryKey(_pw), throwsA(isA<SessionBusy>()));
      await expectLater(
        s2.resetPasswordUnlocked('another new password'),
        throwsA(isA<SessionBusy>()),
      );
      await expectLater(s2.unlockWithDataKey(dk), throwsA(isA<SessionBusy>()));
      await expectLater(
        s2.createVault(_pw, confirmRecoveryKey: (k) async => true),
        throwsA(isA<SessionBusy>()),
      );
      gate.complete();
      await first;
    });

    test('lock() during the KDF keeps the session locked', () async {
      await create();
      s.lock();
      final s2 = newSession(runner: gatedRunner);
      addTearDown(s2.dispose);
      final f = s2.unlock(_pw);
      await pump();
      s2.lock();
      gate.complete();
      await f;
      expect(s2.isUnlocked, isFalse);
      expect(s2.dataKey, isNull);
      expect(s2.vault, isNull);
      expect(lock.state, LockState.locked);
    });

    test('lock() during housekeeping keeps the session locked', () async {
      await create();
      s.lock();
      final hook = Completer<void>();
      final s2 = newSession();
      addTearDown(s2.dispose);
      s2.debugHousekeepingHook = () => hook.future;
      final f = s2.unlock(_pw);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      s2.lock();
      hook.complete();
      await f;
      expect(s2.isUnlocked, isFalse);
      expect(s2.dataKey, isNull);
      expect(lock.state, LockState.locked);
    });

    test('dispose during an unlock: no key, no notify after dispose', () async {
      await create();
      s.lock();
      final s2 = newSession(runner: gatedRunner);
      final f = s2.unlock(_pw);
      await pump();
      s2.dispose();
      gate.complete();
      await f; // would throw if it notified a disposed notifier
      expect(s2.isUnlocked, isFalse);
    });

    test('parallel createVault: second is SessionBusy, header key is the '
        'session key', () async {
      final confirm = Completer<bool>();
      final first = s.createVault(
        _pw,
        confirmRecoveryKey: (k) => confirm.future,
      );
      await pump();
      await expectLater(
        s.createVault(
          'another password',
          confirmRecoveryKey: (k) async => true,
        ),
        throwsA(isA<SessionBusy>()),
      );
      confirm.complete(true);
      expect(await first, isTrue);
      final sessionKey = await s.dataKey!.extractBytes();
      s.lock();
      final s3 = newSession();
      addTearDown(s3.dispose);
      await s3.unlock(_pw);
      expect(await s3.dataKey!.extractBytes(), sessionKey);
    });

    test('lock() while the recovery key is being confirmed: vault kept, '
        'session stays locked', () async {
      final confirm = Completer<bool>();
      final f = s.createVault(_pw, confirmRecoveryKey: (k) => confirm.future);
      await pump();
      s.lock();
      confirm.complete(true);
      expect(await f, isTrue);
      expect(s.hasVault, isTrue);
      expect(s.isUnlocked, isFalse);
      expect(s.dataKey, isNull);
      expect(lock.state, LockState.locked);
      await s.unlock(_pw); // the written vault is valid
      expect(s.isUnlocked, isTrue);
    });

    test('createVault rollback: removes the header, keeps what existed, '
        'and a retry works', () async {
      final sep = Platform.pathSeparator;
      // records/ already exists with a file; blobs is in the way (a file),
      // so Vault.open fails after the header was written.
      final records = Directory('${root.path}${sep}records')..createSync();
      final keep = File('${records.path}${sep}keep.bin')
        ..writeAsBytesSync([1, 2, 3]);
      final blocker = File('${root.path}${sep}blobs')..writeAsStringSync('x');

      await expectLater(
        s.createVault(_pw, confirmRecoveryKey: (k) async => true),
        throwsA(isA<FileSystemException>()),
      );
      expect(file('vault.json').existsSync(), isFalse);
      expect(s.hasVault, isFalse);
      expect(s.isUnlocked, isFalse);
      expect(keep.readAsBytesSync(), [1, 2, 3]);
      expect(blocker.readAsStringSync(), 'x');

      blocker.deleteSync();
      expect(
        await s.createVault(_pw, confirmRecoveryKey: (k) async => true),
        isTrue,
      );
      expect(keep.existsSync(), isTrue);
    });

    test('createVault: a failing header write deletes nothing', () async {
      final sep = Platform.pathSeparator;
      // vault.json is a directory, so writeHeader itself fails.
      Directory('${root.path}${sep}vault.json').createSync();
      final records = Directory('${root.path}${sep}records')..createSync();
      final keep = File('${records.path}${sep}keep.bin')..writeAsBytesSync([9]);
      await expectLater(
        s.createVault(_pw, confirmRecoveryKey: (k) async => true),
        throwsA(isA<Exception>()),
      );
      expect(keep.readAsBytesSync(), [9]);
      expect(Directory('${root.path}${sep}vault.json').existsSync(), isTrue);
    });

    test('unlockWithDataKey: missing settings record is WrongSecret, '
        'not counted', () async {
      await create();
      final key = s.dataKey!;
      s.lock();
      final records = Directory('${root.path}${Platform.pathSeparator}records');
      for (final e in records.listSync()) {
        e.deleteSync();
      }
      await expectLater(s.unlockWithDataKey(key), throwsA(isA<WrongSecret>()));
      expect(s.isUnlocked, isFalse);
      expect(lock.failedAttempts, 0);
    });

    test(
      'resetPasswordUnlocked only after recovery key or fingerprint',
      () async {
        final key = await create();
        // created session
        await expectLater(
          s.resetPasswordUnlocked('reset password 123'),
          throwsStateError,
        );
        // password session
        s.lock();
        await s.unlock(_pw);
        await expectLater(
          s.resetPasswordUnlocked('reset password 123'),
          throwsStateError,
        );
        // fingerprint session
        final dk = s.dataKey!;
        s.lock();
        await s.unlockWithDataKey(dk);
        await s.resetPasswordUnlocked('reset password 123');
        // recovery session; the flag is cleared by lock()
        s.lock();
        await s.unlockWithRecoveryKey(key);
        await s.resetPasswordUnlocked('reset password 456');
        s.lock();
        await s.unlock('reset password 456');
        await expectLater(
          s.resetPasswordUnlocked('reset password 789'),
          throwsStateError,
        );
      },
    );
  });

  group('default isolate runner', () {
    test(
      'create, wrong password, unlock, change password and new recovery key',
      () async {
        final real = SessionController(
          root: root,
          cacheDir: cache,
          lock: lock,
          nowMs: () => now,
          kdf: _fast,
          biometric: FakeBiometricUnlock(),
        );
        addTearDown(real.dispose);
        late String key;
        await real.createVault(
          _pw,
          hint: 'h',
          confirmRecoveryKey: (k) async {
            key = k;
            return true;
          },
        );
        expect(real.isUnlocked, isTrue);
        expect(await real.dataKey!.extractBytes(), hasLength(32));
        real.lock();
        await expectLater(
          real.unlock('wrong password!'),
          throwsA(isA<WrongSecret>()),
        );
        await expectLater(
          real.unlockWithRecoveryKey('abc'),
          throwsA(isA<MalformedRecoveryKey>()),
        );
        await real.unlock(_pw);
        await real.changePassword(_pw, 'a brand new password');
        final newKey = await real.newRecoveryKey('a brand new password');
        real.lock();
        await real.unlockWithRecoveryKey(newKey);
        expect(real.isUnlocked, isTrue);
        expect(newKey, isNot(key));
      },
    );
  });
}

SecretKey _someOtherKey() =>
    SecretKey(List<int>.generate(32, (i) => (i * 7 + 3) & 0xff));

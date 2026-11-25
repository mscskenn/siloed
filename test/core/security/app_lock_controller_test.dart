import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:dockeeper/core/security/app_lock_controller.dart';

void main() {
  late int now;
  late int seconds;

  AppLockController make({int failedAttempts = 0, int? lastFailureMs}) =>
      AppLockController(
        nowMs: () => now,
        autoLockSeconds: () => seconds,
        failedAttempts: failedAttempts,
        lastFailureMs: lastFailureMs,
      );

  setUp(() {
    now = 1000000;
    seconds = 90;
  });

  group('auto-lock', () {
    test('starts locked; unlocked() unlocks', () {
      final c = make();
      expect(c.state, LockState.locked);
      c.unlocked();
      expect(c.state, LockState.unlocked);
    });

    test('inactivity past the timeout locks at the next check', () {
      final c = make()..unlocked();
      now += 89 * 1000;
      c.checkIdle();
      expect(c.state, LockState.unlocked);
      now += 1000;
      c.checkIdle();
      expect(c.state, LockState.locked);
    });

    test('activity inside the timeout does not lock', () {
      final c = make()..unlocked();
      for (var i = 0; i < 5; i++) {
        now += 60 * 1000;
        c.touch();
        c.checkIdle();
        expect(c.state, LockState.unlocked);
      }
    });

    test('touch resets the timer', () {
      final c = make()..unlocked();
      now += 80 * 1000;
      c.touch();
      now += 80 * 1000;
      c.checkIdle();
      expect(c.state, LockState.unlocked);
      now += 10 * 1000;
      c.checkIdle();
      expect(c.state, LockState.locked);
    });

    test('touch after the timeout does not revive the session', () {
      final c = make()..unlocked();
      now += 200 * 1000;
      c.touch();
      expect(c.state, LockState.locked);
      c.touch();
      expect(c.state, LockState.locked);
    });

    test('touch while locked does nothing', () {
      final c = make();
      c.touch();
      expect(c.state, LockState.locked);
    });

    test('pause 20 s then resume stays unlocked', () {
      final c = make()..unlocked();
      c.onLifecycle(AppLifecycleState.inactive);
      c.onLifecycle(AppLifecycleState.paused);
      now += 20 * 1000;
      c.onLifecycle(AppLifecycleState.resumed);
      expect(c.state, LockState.unlocked);
    });

    test('pause 120 s then resume locks', () {
      final c = make()..unlocked();
      c.onLifecycle(AppLifecycleState.paused);
      now += 120 * 1000;
      expect(c.state, LockState.unlocked); // no timer; locks at next check
      c.onLifecycle(AppLifecycleState.resumed);
      expect(c.state, LockState.locked);
    });

    test('pausing does not reset the activity time', () {
      final c = make()..unlocked();
      now += 60 * 1000;
      c.onLifecycle(AppLifecycleState.hidden);
      now += 40 * 1000;
      c.onLifecycle(AppLifecycleState.resumed);
      expect(c.state, LockState.locked);
    });

    test('detached locks', () {
      final c = make()..unlocked();
      c.onLifecycle(AppLifecycleState.detached);
      expect(c.state, LockState.locked);
    });

    group('outside the app on purpose (picker, camera)', () {
      test('open for 10 minutes: no lock; 90 s idle after return locks',
          () async {
        final c = make()..unlocked();
        final gate = Completer<void>();
        final run = c.duringExternalActivity(() => gate.future);
        c.onLifecycle(AppLifecycleState.paused);
        now += 10 * 60 * 1000;
        c.checkIdle();
        c.onLifecycle(AppLifecycleState.resumed);
        expect(c.state, LockState.unlocked);
        gate.complete();
        await run;
        expect(c.state, LockState.unlocked);
        now += 89 * 1000;
        c.checkIdle();
        expect(c.state, LockState.unlocked); // the timer restarted on return
        now += 1000;
        c.checkIdle();
        expect(c.state, LockState.locked);
      });

      test('a plain 120 s background pause still locks', () {
        final c = make()..unlocked();
        c.onLifecycle(AppLifecycleState.paused);
        now += 120 * 1000;
        c.onLifecycle(AppLifecycleState.resumed);
        expect(c.state, LockState.locked);
      });

      test('detached during the picker locks', () {
        final c = make()..unlocked();
        final gate = Completer<void>();
        unawaited(c.duringExternalActivity(() => gate.future));
        c.onLifecycle(AppLifecycleState.detached);
        expect(c.state, LockState.locked);
        gate.complete();
      });

      test('overlapping calls: the mode lasts until the last one ends',
          () async {
        final c = make()..unlocked();
        final a = Completer<void>(), b = Completer<void>();
        final ra = c.duringExternalActivity(() => a.future);
        final rb = c.duringExternalActivity(() => b.future);
        a.complete();
        await ra;
        now += 10 * 60 * 1000;
        c.checkIdle();
        expect(c.state, LockState.unlocked);
        b.complete();
        await rb;
        now += 90 * 1000;
        c.checkIdle();
        expect(c.state, LockState.locked);
      });

      test('the mode ends when the action throws, and the error passes on',
          () async {
        final c = make()..unlocked();
        await expectLater(
          c.duringExternalActivity<void>(() async => throw StateError('x')),
          throwsStateError,
        );
        now += 90 * 1000;
        c.checkIdle();
        expect(c.state, LockState.locked);
      });
    });

    test('autoLockSeconds 0 or negative behaves as 180 (3 minutes)', () {
      seconds = 0;
      final c = make()..unlocked();
      now += 179 * 1000;
      c.checkIdle();
      expect(c.state, LockState.unlocked);
      now += 1000;
      c.checkIdle();
      expect(c.state, LockState.locked);
      expect(c.lockedByInactivity, isTrue);
      seconds = -5;
      c.unlocked();
      expect(c.lockedByInactivity, isFalse);
      now += 179 * 1000;
      c.checkIdle();
      expect(c.state, LockState.unlocked);
      now += 1000;
      c.checkIdle();
      expect(c.state, LockState.locked);
      expect(c.lockedByInactivity, isTrue);
    });

    test('a timeout change is picked up live', () {
      final c = make()..unlocked();
      now += 40 * 1000;
      c.checkIdle();
      expect(c.state, LockState.unlocked);
      seconds = 30;
      c.checkIdle();
      expect(c.state, LockState.locked);
    });

    test('clock moved backwards locks', () {
      final c = make()..unlocked();
      now -= 5000;
      c.checkIdle();
      expect(c.state, LockState.locked);
    });

    test('listeners are notified once per real state change', () {
      final c = make();
      var calls = 0;
      c.addListener(() => calls++);
      c.lock(); // already locked
      expect(calls, 0);
      c.unlocked();
      expect(calls, 1);
      c.unlocked(); // already unlocked
      expect(calls, 1);
      c.touch();
      c.checkIdle();
      expect(calls, 1);
      c.lock();
      expect(calls, 2);
      c.lock();
      expect(calls, 2);
    });
  });

  group('throttling', () {
    test('failures 1-4 give no delay, 5th 30000, 6th 60000', () {
      final c = make();
      expect(c.msUntilNextAttempt(), 0);
      for (var i = 1; i <= 4; i++) {
        c.recordFailure();
        expect(c.failedAttempts, i);
        expect(c.msUntilNextAttempt(), 0);
      }
      c.recordFailure();
      expect(c.msUntilNextAttempt(), 30000);
      c.recordFailure();
      expect(c.msUntilNextAttempt(), 60000);
      c.recordFailure();
      expect(c.msUntilNextAttempt(), 120000);
    });

    test('delay never exceeds 600000; 50 failures give exactly 600000', () {
      final c = make();
      var max = 0;
      for (var i = 0; i < 50; i++) {
        c.recordFailure();
        final d = c.msUntilNextAttempt();
        if (d > max) max = d;
      }
      expect(max, 600000);
      expect(c.msUntilNextAttempt(), 600000);
      for (var i = 0; i < 5000; i++) {
        c.recordFailure();
      }
      expect(c.msUntilNextAttempt(), 600000);
    });

    test('recordSuccess resets the counter', () {
      final c = make();
      for (var i = 0; i < 6; i++) {
        c.recordFailure();
      }
      c.recordSuccess();
      expect(c.failedAttempts, 0);
      expect(c.lastFailureMs, isNull);
      expect(c.msUntilNextAttempt(), 0);
    });

    test('msUntilNextAttempt counts down and reaches 0', () {
      final c = make();
      for (var i = 0; i < 5; i++) {
        c.recordFailure();
      }
      expect(c.msUntilNextAttempt(), 30000);
      now += 10000;
      expect(c.msUntilNextAttempt(), 20000);
      now += 20000;
      expect(c.msUntilNextAttempt(), 0);
      now += 50000;
      expect(c.msUntilNextAttempt(), 0);
    });

    test('clock set backwards never exceeds the delay', () {
      final c = make();
      for (var i = 0; i < 5; i++) {
        c.recordFailure();
      }
      now -= 3600 * 1000;
      expect(c.msUntilNextAttempt(), 30000);
    });

    test('initial failedAttempts / lastFailureMs restore the delay', () {
      final c = make(failedAttempts: 6, lastFailureMs: now - 10000);
      expect(c.failedAttempts, 6);
      expect(c.lastFailureMs, now - 10000);
      expect(c.msUntilNextAttempt(), 50000);
    });

    test('negative initial failedAttempts throws', () {
      expect(() => make(failedAttempts: -1), throwsArgumentError);
    });

    test('failures do not change the lock state', () {
      final c = make()..unlocked();
      for (var i = 0; i < 10; i++) {
        c.recordFailure();
      }
      expect(c.state, LockState.unlocked);
    });
  });

  test('never wipes data: source has no delete/wipe wording or vault imports',
      () {
    final src =
        File('lib/core/security/app_lock_controller.dart').readAsStringSync();
    final lower = src.toLowerCase();
    for (final word in ['delete', 'wipe', 'purge', 'erase', 'destroy']) {
      expect(lower.contains(word), isFalse, reason: 'found "$word"');
    }
    expect(src.contains('core/vault'), isFalse);
    expect(src.contains('domain/'), isFalse);
  });
}

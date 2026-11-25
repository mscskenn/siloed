import 'package:flutter/widgets.dart';

enum LockState { locked, unlocked }

/// Why the vault is currently locked.
enum LockReason { initial, manual, inactivity }

/// Decides when the app locks after inactivity and how long the unlock
/// screen must wait after wrong passwords.
///
/// The controller owns no timer: the app shell calls [checkIdle] periodically
/// and on resume. Wrong passwords only slow down further attempts (capped
/// delay); nothing in here touches stored data.
class AppLockController extends ChangeNotifier {
  AppLockController({
    required this._nowMs,
    required this._autoLockSeconds,
    int failedAttempts = 0,
    this._lastFailureMs,
  }) : _failedAttempts = failedAttempts {
    if (failedAttempts < 0) {
      throw ArgumentError.value(
          failedAttempts, 'failedAttempts', 'must not be negative');
    }
  }

  static const int _defaultSeconds = 180;
  static const int _baseDelayMs = 30000;
  static const int _maxDelayMs = 600000;

  final int Function() _nowMs;
  final int Function() _autoLockSeconds;

  LockState _state = LockState.locked;
  LockReason _lastLockReason = LockReason.initial;
  int _lastActivityMs = 0;
  int _failedAttempts;
  int? _lastFailureMs;
  int _externalDepth = 0;

  LockState get state => _state;
  LockReason get lastLockReason => _lastLockReason;
  bool get lockedByInactivity =>
      _state == LockState.locked && _lastLockReason == LockReason.inactivity;
  int get failedAttempts => _failedAttempts;
  int? get lastFailureMs => _lastFailureMs;

  void _setState(LockState s) {
    if (_state == s) return;
    _state = s;
    notifyListeners();
  }

  void unlocked() {
    _lastLockReason = LockReason.initial;
    _lastActivityMs = _nowMs();
    _setState(LockState.unlocked);
  }

  void lock({LockReason reason = LockReason.manual}) {
    _lastLockReason = reason;
    _setState(LockState.locked);
  }

  /// Runs [run] (the file picker or the camera, which take the user out of
  /// the app on purpose). While any such call is running, the inactivity
  /// check and a resume never lock; a detached app still does. When the last
  /// one ends, the inactivity timer restarts from that moment. Calls may
  /// overlap. John's decision, 2026-11-23.
  Future<T> duringExternalActivity<T>(Future<T> Function() run) async {
    _externalDepth++;
    try {
      return await run();
    } finally {
      _externalDepth--;
      if (_externalDepth == 0) _lastActivityMs = _nowMs();
    }
  }

  /// Locks when unlocked and idle for at least the timeout. A clock that
  /// moved backwards counts as expired.
  void checkIdle() {
    if (_state != LockState.unlocked) return;
    if (_externalDepth > 0) return;
    final configured = _autoLockSeconds();
    final seconds = configured <= 0 ? _defaultSeconds : configured;
    final elapsed = _nowMs() - _lastActivityMs;
    if (elapsed < 0 || elapsed >= seconds * 1000) {
      lock(reason: LockReason.inactivity);
    }
  }

  /// Any user activity. A late touch after the timeout does not revive the
  /// session.
  void touch() {
    if (_state != LockState.unlocked) return;
    checkIdle();
    if (_state != LockState.unlocked) return;
    _lastActivityMs = _nowMs();
  }

  void onLifecycle(AppLifecycleState s) {
    switch (s) {
      case AppLifecycleState.resumed:
        checkIdle();
      case AppLifecycleState.detached:
        lock();
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        break;
    }
  }

  int _delayFor(int n) {
    if (n <= 4) return 0;
    final exp = n - 5;
    if (exp >= 5) return _maxDelayMs; // 30000 * 2^5 already exceeds the cap
    final d = _baseDelayMs * (1 << exp);
    return d > _maxDelayMs ? _maxDelayMs : d;
  }

  int msUntilNextAttempt() {
    final last = _lastFailureMs;
    if (last == null) return 0;
    final delay = _delayFor(_failedAttempts);
    if (delay == 0) return 0;
    final remaining = last + delay - _nowMs();
    if (remaining < 0) return 0;
    return remaining > delay ? delay : remaining;
  }

  void recordFailure() {
    _failedAttempts++;
    _lastFailureMs = _nowMs();
  }

  void recordSuccess() {
    _failedAttempts = 0;
    _lastFailureMs = null;
  }
}

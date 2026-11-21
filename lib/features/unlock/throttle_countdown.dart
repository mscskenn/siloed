import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/security/app_lock_controller.dart';

/// Seconds left of the wait after too many wrong tries. Reads the lock
/// controller's clock, so it stays right after the app restarts. A one-second
/// timer runs only while there is something to count down.
class ThrottleCountdown extends ChangeNotifier {
  ThrottleCountdown(this._lock) {
    refresh();
  }

  final AppLockController _lock;
  Timer? _timer;
  int _seconds = 0;
  bool _disposed = false;

  /// Whole seconds left, rounded up. 0 when a new try is allowed.
  int get seconds => _seconds;
  bool get waiting => _seconds > 0;

  /// Re-reads the lock controller. Call after every failed try.
  void refresh() {
    if (_disposed) return;
    final ms = _lock.msUntilNextAttempt();
    final next = ms <= 0 ? 0 : (ms + 999) ~/ 1000;
    if (next > 0) {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => refresh());
    } else {
      _timer?.cancel();
      _timer = null;
    }
    if (next != _seconds) {
      _seconds = next;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}

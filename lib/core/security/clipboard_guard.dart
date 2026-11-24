import 'dart:async';

import 'package:flutter/services.dart';

/// Puts text on the clipboard and removes it again: [clearAfter] later, or at
/// once through [clearNow] (the lock). Nothing decrypted should outlive a
/// lock, and the clipboard is shared with every other app.
///
/// It only ever WRITES the clipboard (an empty text), never reads it: on
/// Android 12 and later a read shows a "pasted from your clipboard" notice
/// and a read in the background is blocked. The price is that something the
/// person copied in another app within the minute is wiped too. If the app
/// process is killed within the minute, the timer dies with it.
class ClipboardGuard {
  ClipboardGuard({this.clearAfter = const Duration(seconds: 60)});

  static final ClipboardGuard instance = ClipboardGuard();

  final Duration clearAfter;

  Timer? _timer;

  // A copy whose write was sent but is not confirmed yet counts as pending: a
  // lock in that moment must still clear it. [_generation] says which copy may
  // start the timer: a clear or a newer copy makes older ones stand down.
  int _generation = 0;
  int _writing = 0;

  /// A copy is waiting to be cleared (its timer runs, or its write is still
  /// on the way).
  bool get pending => _timer != null || _writing > 0;

  /// Copies [text] and (re)starts the timer.
  Future<void> copy(String text) async {
    _timer?.cancel();
    _timer = null;
    final mine = ++_generation;
    _writing++;
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } finally {
      _writing--;
    }
    // Cleared or replaced while the write was on the way: no timer for this one.
    if (mine != _generation) return;
    _timer = Timer(clearAfter, () {
      _timer = null;
      unawaited(_write(''));
    });
  }

  /// Clears the clipboard now, only if a copy is waiting to be cleared.
  Future<void> clearNow() async {
    if (!pending) return;
    _timer?.cancel();
    _timer = null;
    _generation++;
    await _write('');
  }

  Future<void> _write(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      // Nothing more can be done (no platform, process ending).
    }
  }
}

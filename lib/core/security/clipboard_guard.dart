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

  /// A copy is waiting to be cleared.
  bool get pending => _timer != null;

  /// Copies [text] and (re)starts the timer.
  Future<void> copy(String text) async {
    _timer?.cancel();
    _timer = null;
    await Clipboard.setData(ClipboardData(text: text));
    _timer = Timer(clearAfter, () {
      _timer = null;
      unawaited(_write(''));
    });
  }

  /// Clears the clipboard now, only if a copy is waiting to be cleared.
  Future<void> clearNow() async {
    if (_timer == null) return;
    _timer!.cancel();
    _timer = null;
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

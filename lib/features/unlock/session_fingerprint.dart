part of 'session_controller.dart';

/// Fingerprint unlock implementation of [SessionController], extracted to its
/// own part file so `session_controller.dart` stays focused.
const Duration _disableFingerprintWaitTimeout = Duration(seconds: 5);

Future<void> _sessionEnableFingerprint(
  SessionController s,
  String password,
) => s._exclusive(() async {
  s._requireUnlocked();
  final epoch = s._epoch;
  await s._verifiedHeader(password);
  if (s._disposed || epoch != s._epoch) return; // locked while checking
  await s._biometric.enable(s._dataKey!);
  if (s._disposed || epoch != s._epoch) {
    // Locked while the prompt was open: leave no key and no flag behind.
    await s._removeStoredKey();
    return;
  }
  s._prefs = s._prefs.copyWith(fingerprintEnabled: true);
  try {
    await s._writePrefs();
  } catch (_) {
    // The flag could not be saved: do not leave a key nobody will ask for.
    s._prefs = s._prefs.copyWith(fingerprintEnabled: false);
    await s._removeStoredKey();
    rethrow;
  }
  s._notify();
});

Future<void> _sessionDisableFingerprint(SessionController s) async {
  final deadline = DateTime.now().add(_disableFingerprintWaitTimeout);
  while (s._busy) {
    final remaining = deadline.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      await s._disableFingerprintNow();
      return;
    }
    final signal = (s._idleSignal ??= Completer<void>()).future;
    try {
      await signal.timeout(remaining);
    } on TimeoutException {
      await s._disableFingerprintNow();
      return;
    }
  }
  await s._exclusive(s._disableFingerprintNow);
}

Future<void> _sessionUnlockWithFingerprint(SessionController s) =>
    s._exclusive(() async {
      final epoch = s._epoch;
      final SecretKey? key;
      try {
        key = await s._biometric.unlock();
      } on FingerprintKeyGone {
        await s._turnOffBecauseKeyIsUnusable();
        return;
      }
      if (key == null) return;
      try {
        await s._unlockWithDataKey(key, epoch);
      } on WrongSecret {
        await s._turnOffBecauseKeyIsUnusable();
      }
    });

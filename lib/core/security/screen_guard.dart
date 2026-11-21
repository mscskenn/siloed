import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Blocks screenshots, screen recording and the recents-screen preview
/// (Android FLAG_SECURE).
///
/// The real protection is native: MainActivity sets the flag in onCreate, so it
/// is on from the first frame and returns after the activity is recreated.
/// [apply] only re-asserts it (app start, every resume). A failed call can
/// only leave the native default in place, so errors are swallowed.
class ScreenGuard {
  ScreenGuard._();

  /// Demo builds for portfolio images (sample documents only) pass
  /// `--dart-define=ALLOW_SCREENSHOTS=true`.
  static const bool allowScreenshots = bool.fromEnvironment(
    'ALLOW_SCREENSHOTS',
  );

  @visibleForTesting
  static const MethodChannel channel = MethodChannel('dockeeper/window');

  /// Sends `setSecure(!allow)`. [allow] defaults to [allowScreenshots]; only
  /// tests pass it.
  static Future<void> apply({bool? allow}) async {
    try {
      await channel.invokeMethod<void>(
        'setSecure',
        !(allow ?? allowScreenshots),
      );
    } on MissingPluginException catch (e) {
      debugPrint('Screen guard: no native side (${e.runtimeType})');
    } on PlatformException catch (e) {
      debugPrint('Screen guard failed (${e.runtimeType})');
    }
  }
}

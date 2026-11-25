import 'dart:async';

import 'package:dockeeper/core/security/screen_guard.dart';
import 'package:flutter_test/flutter_test.dart';

/// Silences benign MissingPluginException noise from ScreenGuard.apply() across
/// widget tests that pump DocKeeperApp. screen_guard_test.dart installs and
/// clears its own mock handler per test.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(ScreenGuard.channel, (_) async => null);
  await testMain();
}

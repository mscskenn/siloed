import 'package:dockeeper/app.dart';
import 'package:dockeeper/core/security/screen_guard.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features/ui_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <Object?>[];
  var fail = false;

  setUp(() {
    calls.clear();
    fail = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ScreenGuard.channel, (call) async {
          if (call.method == 'setSecure') calls.add(call.arguments);
          if (fail) throw PlatformException(code: 'x');
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ScreenGuard.channel, null);
  });

  test('screenshots are blocked unless the define is set', () {
    expect(ScreenGuard.allowScreenshots, isFalse);
  });

  test('apply() sends setSecure(true) by default', () async {
    await ScreenGuard.apply();
    expect(calls, [true]);
  });

  test('apply(allow: true) sends setSecure(false)', () async {
    await ScreenGuard.apply(allow: true);
    expect(calls, [false]);
  });

  test('a failing channel is swallowed', () async {
    fail = true;
    await ScreenGuard.apply();
    expect(calls, [true]);
  });

  test('a missing channel is swallowed', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ScreenGuard.channel, null);
    await ScreenGuard.apply();
  });

  group('through the real DocKeeperApp', () {
    late Harness h;
    setUp(() => h = Harness());
    tearDown(() => h.dispose());

    testWidgets('applies on start and on every resume', (tester) async {
      setWindow(tester);
      await tester.pumpWidget(
        DocKeeperApp(
          rootDir: h.root,
          cacheDir: h.cache,
          nowMs: () => h.now,
          kdf: fastKdf,
          runKdf: immediateRunner,
          biometric: h.biometric,
        ),
      );
      await tester.pump();
      expect(calls, [true]);

      final b = tester.binding;
      b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      b.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      b.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(calls, [true]);
      b.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      b.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(calls, [true, true]);
    });

    testWidgets('applies on start through the async path', (tester) async {
      setWindow(tester);
      await tester.pumpWidget(
        DocKeeperApp(
          resolveDirs: () async {
            await Future<void>.value();
            return (h.root, h.cache);
          },
          nowMs: () => h.now,
          kdf: fastKdf,
          runKdf: immediateRunner,
          biometric: h.biometric,
        ),
      );
      expect(calls, [true]);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      expect(calls, [true]);
    });
  });
}

// Task 18a ruling 12: copied text is removed from the clipboard 60 s later,
// and at lock. The guard only ever WRITES the clipboard, never reads it.
import 'dart:async';

import 'package:dockeeper/core/security/clipboard_guard.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          calls.add(call);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  List<String> written() => [
    for (final c in calls)
      if (c.method == 'Clipboard.setData')
        (c.arguments as Map)['text'] as String,
  ];

  test('the default delay is 60 seconds', () {
    expect(ClipboardGuard().clearAfter, const Duration(seconds: 60));
    expect(ClipboardGuard.instance.clearAfter, const Duration(seconds: 60));
  });

  testWidgets('copy writes the text; 60 s later an empty text', (tester) async {
    final g = ClipboardGuard();
    await g.copy('Total 12.50');
    expect(written(), ['Total 12.50']);
    expect(g.pending, isTrue);

    await tester.pump(const Duration(seconds: 59));
    expect(written(), ['Total 12.50'], reason: 'not yet');
    await tester.pump(const Duration(seconds: 1));
    expect(written(), ['Total 12.50', '']);
    expect(g.pending, isFalse);
  });

  testWidgets('a second copy restarts the timer', (tester) async {
    final g = ClipboardGuard();
    await g.copy('one');
    await tester.pump(const Duration(seconds: 40));
    await g.copy('two');
    await tester.pump(const Duration(seconds: 40));
    expect(written(), [
      'one',
      'two',
    ], reason: '80 s after the first copy, 40 s after the second');
    await tester.pump(const Duration(seconds: 20));
    expect(written(), ['one', 'two', '']);
  });

  testWidgets('clearNow clears at once and cancels the timer', (tester) async {
    final g = ClipboardGuard();
    await g.copy('secret');
    await g.clearNow();
    expect(written(), ['secret', '']);
    expect(g.pending, isFalse);
    await tester.pump(const Duration(seconds: 90));
    expect(written(), ['secret', ''], reason: 'no second clear');
  });

  testWidgets('clearNow with nothing copied writes nothing', (tester) async {
    final g = ClipboardGuard();
    await g.clearNow();
    expect(written(), isEmpty);
    await g.copy('a');
    await tester.pump(const Duration(seconds: 60));
    calls.clear();
    await g.clearNow();
    expect(written(), isEmpty, reason: 'already cleared');
  });

  testWidgets('a custom delay is used', (tester) async {
    final g = ClipboardGuard(clearAfter: const Duration(seconds: 5));
    await g.copy('x');
    await tester.pump(const Duration(seconds: 5));
    expect(written(), ['x', '']);
  });

  testWidgets('the clipboard is never read', (tester) async {
    final g = ClipboardGuard();
    await g.copy('a');
    await tester.pump(const Duration(seconds: 30));
    await g.copy('b');
    await g.clearNow();
    await g.copy('c');
    await tester.pump(const Duration(seconds: 60));
    expect(calls.where((c) => c.method == 'Clipboard.getData'), isEmpty);
    expect(calls.map((c) => c.method).toSet(), {'Clipboard.setData'});
  });

  testWidgets(
    'a lock (clearNow) while the copy is still being written clears it at the end',
    (tester) async {
      // The platform holds the first setData call until the test lets go.
      final gate = Completer<void>();
      var first = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            calls.add(call);
            if (first && call.method == 'Clipboard.setData') {
              first = false;
              await gate.future;
            }
            return null;
          });
      final g = ClipboardGuard();
      final copying = g.copy('secret');
      await tester.pump();
      expect(g.pending, isTrue, reason: 'a copy in flight counts as pending');
      final clearing = g.clearNow();
      gate.complete();
      await copying;
      await clearing;
      expect(written(), [
        'secret',
        '',
      ], reason: 'the last write is the empty text');
      expect(g.pending, isFalse, reason: 'no timer is left');
      await tester.pump(const Duration(seconds: 90));
      expect(written(), ['secret', ''], reason: 'no later write');
    },
  );

  testWidgets(
    'a newer copy during a slow older one keeps only the newer timer',
    (tester) async {
      final gate = Completer<void>();
      var first = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            calls.add(call);
            if (first && call.method == 'Clipboard.setData') {
              first = false;
              await gate.future;
            }
            return null;
          });
      final g = ClipboardGuard();
      final older = g.copy('one');
      await tester.pump();
      await g.copy('two');
      await tester.pump(const Duration(seconds: 50));
      gate.complete();
      await older;
      await tester.pump(const Duration(seconds: 10));
      expect(written(), [
        'one',
        'two',
        '',
      ], reason: 'cleared 60 s after the newer copy, once');
    },
  );
}

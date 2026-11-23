import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/crypto/kdf.dart';
import 'package:dockeeper/core/security/app_lock_controller.dart';
import 'package:dockeeper/core/security/biometric_unlock.dart';
import 'package:dockeeper/features/common/labeled_input.dart';
import 'package:dockeeper/features/unlock/session_controller.dart';
import 'package:dockeeper/features/unlock/unlocked_services.dart';
import 'package:dockeeper/l10n/app_delegates.dart';
import 'package:dockeeper/l10n/app_localizations.dart';
import 'package:dockeeper/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Small key-derivation settings so tests run fast.
const fastKdf = KdfParams(1024, 1, 1);

/// Runs key derivation inline (no isolate).
Future<T> immediateRunner<T>(Future<T> Function() work) => work();

const testPassword = 'correct horse battery';

/// A real session on temporary folders with a fake clock.
class Harness {
  Harness({this.queueFactory, this.edgeDetectorFactory}) {
    tmp = Directory.systemTemp.createTempSync('ui_test');
    root = Directory('${tmp.path}${Platform.pathSeparator}vault')..createSync();
    cache = Directory('${tmp.path}${Platform.pathSeparator}cache')
      ..createSync();
    lock = AppLockController(nowMs: () => now, autoLockSeconds: () => 90);
    session = newSession(lock);
  }

  late final Directory tmp;
  late final Directory root;
  late final Directory cache;
  late final AppLockController lock;
  late final SessionController session;

  /// Makes the processing queue of each unlocked session. Null: the real one.
  final QueueFactory? queueFactory;

  /// Makes the edge detector of a capture flow. Null: the real one.
  final EdgeDetectorFactory? edgeDetectorFactory;

  /// The fingerprint stand-in the session was built with.
  final FakeBiometricUnlock biometric = FakeBiometricUnlock();

  /// Fake time in milliseconds. Tests move it forward.
  int now = 300 * 86400000;

  SessionController newSession(AppLockController l) => SessionController(
    root: root,
    cacheDir: cache,
    lock: l,
    nowMs: () => now,
    kdf: fastKdf,
    runKdf: immediateRunner,
    biometric: biometric,
    queueFactory: queueFactory,
    edgeDetectorFactory: edgeDetectorFactory,
  );

  File file(String name) => File('${root.path}${Platform.pathSeparator}$name');

  /// Creates a vault (real file I/O: call inside `tester.runAsync`). Returns
  /// the recovery key and the data key. The session is left locked.
  Future<({String recoveryKey, SecretKey dataKey})> seed({
    String password = testPassword,
    String? hint,
  }) async {
    late String key;
    await session.createVault(
      password,
      hint: hint,
      confirmRecoveryKey: (k) async {
        key = k;
        return true;
      },
    );
    final dataKey = session.dataKey!;
    session.lock();
    return (recoveryKey: key, dataKey: dataKey);
  }

  void dispose() {
    session.dispose();
    lock.dispose();
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  }
}

/// Sets the test window to [width] dp wide.
void setWindow(WidgetTester tester, {double width = 360, double height = 800}) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

MaterialApp testApp({
  required Widget home,
  String lang = 'en',
  double textScale = 1.0,
}) {
  return MaterialApp(
    theme: AppTheme.warmPaper(),
    locale: Locale(lang),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, c) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: c!,
    ),
    home: home,
  );
}

Future<void> pumpScreen(
  WidgetTester tester,
  Widget home, {
  double width = 360,
  double textScale = 1.0,
  String lang = 'en',
}) async {
  setWindow(tester, width: width);
  await tester.pumpWidget(
    testApp(home: home, lang: lang, textScale: textScale),
  );
  await tester.pump();
}

/// Lets real file I/O and real timers run (the test clock stops them), then
/// pumps, until [done] is true.
Future<void> waitFor(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 200; i++) {
    if (done()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    // Advances the test clock too, so route animations finish.
    await tester.pump(const Duration(milliseconds: 50));
  }
  fail('Timed out waiting for the condition');
}

/// Lets pending real I/O finish (for when no condition is easy to name).
Future<void> settleIo(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
  }
}

/// Waits until no button shows "Please wait…" (an unlock or save has ended),
/// then lets pending file writes finish.
Future<void> waitIdle(WidgetTester tester) async {
  await waitFor(tester, () => find.text('Please wait…').evaluate().isEmpty);
  await settleIo(tester);
}

FilledButton filledButton(WidgetTester tester, String label) =>
    tester.widget<FilledButton>(
      find.ancestor(of: find.text(label), matching: find.byType(FilledButton)),
    );

bool isEnabled(WidgetTester tester, String label) =>
    filledButton(tester, label).onPressed != null;

/// Enters [text] into the input whose label is [label].
Future<void> typeInto(WidgetTester tester, String label, String text) async {
  final field = find.descendant(
    of: find.byWidgetPredicate((w) => w is LabeledInput && w.label == label),
    matching: find.byType(TextField),
  );
  await tester.enterText(field, text);
  await tester.pump();
}

/// Taps the widget with [label], scrolling it into view first (the screens
/// scroll at large text sizes).
Future<void> tapLabel(WidgetTester tester, String label) async {
  final f = find.text(label).first;
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pump();
}

/// Reads a file the app is writing in the background: retries while the
/// write is still in progress.
Future<String> readEventually(WidgetTester tester, File file) async {
  for (var i = 0; i < 100; i++) {
    try {
      final text = file.readAsStringSync();
      if (text.isNotEmpty) return text;
    } catch (_) {}
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  fail('File not readable: ${file.path}');
}

/// Handoff hard rules 1 and 2: every tappable element has a text label and is
/// at least 48 dp in both directions.
void expectLabelledAndBigEnough(WidgetTester tester) {
  for (final type in <Type>[ButtonStyleButton, InkWell]) {
    final finder = find.byType(type);
    for (final element in finder.evaluate()) {
      final f = find.byElementPredicate((e) => e == element);
      final size = tester.getSize(f);
      final what = '$type at ${tester.getTopLeft(f)}';
      expect(size.height, greaterThanOrEqualTo(47.9), reason: '$what height');
      expect(size.width, greaterThanOrEqualTo(47.9), reason: '$what width');
      final texts = find.descendant(of: f, matching: find.byType(Text));
      expect(texts, findsWidgets, reason: '$what has no text label');
    }
  }
}

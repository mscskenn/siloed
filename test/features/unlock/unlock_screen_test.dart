import 'package:dockeeper/features/unlock/unlock_screen.dart';
import 'package:dockeeper/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_helpers.dart';

void main() {
  late Harness h;

  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  Future<void> pumpUnlock(
    WidgetTester tester, {
    double width = 360,
    double scale = 1.0,
    String lang = 'en',
    Widget? fingerprintSection,
  }) => pumpScreen(
    tester,
    UnlockScreen(
      session: h.session,
      lock: h.lock,
      fingerprintSection: fingerprintSection,
    ),
    width: width,
    textScale: scale,
    lang: lang,
  );

  Future<void> seed({String? hint}) async {
    await h.seed(hint: hint);
  }

  Future<void> tryPassword(WidgetTester tester, String password) async {
    await typeInto(tester, 'Master password', password);
    await tapLabel(tester, 'Unlock');
    await waitIdle(tester);
  }

  testWidgets('shows the lock screen without a fingerprint button', (
    tester,
  ) async {
    await tester.runAsync(seed);
    await pumpUnlock(tester);
    expect(find.text('Document Keeper'), findsOneWidget);
    expect(find.text('Locked. Your documents are safe.'), findsOneWidget);
    expect(find.text('Use fingerprint'), findsNothing);
    expect(find.text('or'), findsNothing);
    expect(isEnabled(tester, 'Unlock'), isFalse, reason: 'nothing typed yet');
  });

  testWidgets('a supplied fingerprint section is shown (seam for Task 9)', (
    tester,
  ) async {
    await tester.runAsync(seed);
    await pumpUnlock(
      tester,
      fingerprintSection: const Text('FINGERPRINT SEAM'),
    );
    expect(find.text('FINGERPRINT SEAM'), findsOneWidget);
  });

  testWidgets('a wrong password shows the message and counts the failure', (
    tester,
  ) async {
    await tester.runAsync(seed);
    await pumpUnlock(tester);
    await tryPassword(tester, 'not the password');
    final msg = tester.widget<Text>(find.text("That password isn't right."));
    expect(msg.style!.color, AppColors.warnInk);
    expect(h.lock.failedAttempts, 1);
    expect(h.session.prefs.failedAttempts, 1);
    expect(h.session.isUnlocked, isFalse);
  });

  testWidgets('the 5th wrong try shows a 30 second wait and disables Unlock; '
      'it is enabled again when the time has passed', (tester) async {
    await tester.runAsync(seed);
    await pumpUnlock(tester);
    for (var i = 1; i <= 4; i++) {
      await tryPassword(tester, 'wrong password $i');
      expect(find.textContaining('Too many tries'), findsNothing);
      expect(isEnabled(tester, 'Unlock'), isTrue);
    }
    await tryPassword(tester, 'wrong password 5');
    expect(find.text('Too many tries. Wait 30 seconds.'), findsOneWidget);
    expect(find.text("That password isn't right."), findsNothing);
    expect(isEnabled(tester, 'Unlock'), isFalse);

    // 10 seconds later: the countdown has moved.
    h.now += 10000;
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Too many tries. Wait 20 seconds.'), findsOneWidget);
    expect(isEnabled(tester, 'Unlock'), isFalse);

    h.now += 20000;
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Too many tries'), findsNothing);
    expect(isEnabled(tester, 'Unlock'), isTrue);
  });

  testWidgets('opening the screen during a wait shows the countdown', (
    tester,
  ) async {
    await tester.runAsync(seed);
    for (var i = 0; i < 5; i++) {
      h.lock.recordFailure();
    }
    await pumpUnlock(tester);
    expect(find.text('Too many tries. Wait 30 seconds.'), findsOneWidget);
    expect(isEnabled(tester, 'Unlock'), isFalse);
  });

  testWidgets('the countdown rounds up to whole seconds', (tester) async {
    await tester.runAsync(seed);
    for (var i = 0; i < 5; i++) {
      h.lock.recordFailure();
    }
    h.now += 29500; // 500 ms left
    await pumpUnlock(tester);
    expect(find.text('Too many tries. Wait 1 second.'), findsOneWidget);
  });

  testWidgets('Tagalog wait text has one form for any number', (tester) async {
    await tester.runAsync(seed);
    for (var i = 0; i < 5; i++) {
      h.lock.recordFailure();
    }
    h.now += 29500;
    await pumpUnlock(tester, lang: 'tl');
    expect(
      find.text('Masyadong maraming subok. Maghintay ng 1 segundo.'),
      findsOneWidget,
    );
    h.now -= 20000; // 20.5 s left, shown as 21
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.text('Masyadong maraming subok. Maghintay ng 21 segundo.'),
      findsOneWidget,
    );
  });

  testWidgets('the right password unlocks the session', (tester) async {
    await tester.runAsync(seed);
    await pumpUnlock(tester);
    await tester.enterText(find.byType(TextField), testPassword);
    await tester.pump();
    await tapLabel(tester, 'Unlock');
    await waitFor(tester, () => h.session.isUnlocked);
  });

  testWidgets('Show password hint shows the hint and the lock-screen warning', (
    tester,
  ) async {
    await tester.runAsync(() => seed(hint: 'my dog and a street'));
    await pumpUnlock(tester);
    expect(find.text('my dog and a street'), findsNothing);
    await tapLabel(tester, 'Show password hint');
    await tester.pump();
    expect(find.text('my dog and a street'), findsOneWidget);
    expect(
      find.text('Anyone holding the phone can see this hint.'),
      findsOneWidget,
    );
  });

  testWidgets('without a hint it says so', (tester) async {
    await tester.runAsync(seed);
    await pumpUnlock(tester);
    await tapLabel(tester, 'Show password hint');
    await tester.pump();
    expect(find.text('No hint was set'), findsOneWidget);
    expect(find.text('Anyone holding the phone can see this hint.'), findsNothing);
  });

  testWidgets('an unexpected error shows a plain message, never the exception', (
    tester,
  ) async {
    // The app logs only the error type; keep the test output clean.
    final oldPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = oldPrint);
    await tester.runAsync(seed);
    await pumpUnlock(tester);
    h.file('vault.json').deleteSync();
    await tryPassword(tester, 'anything at all');
    expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
    expect(find.textContaining('Exception'), findsNothing);
    expect(find.textContaining('Error'), findsNothing);
    expect(find.textContaining('vault.json'), findsNothing);
    expect(isEnabled(tester, 'Unlock'), isTrue);
  });

  testWidgets('the forgot button opens the recovery screen', (tester) async {
    await tester.runAsync(seed);
    await pumpUnlock(tester);
    await tapLabel(tester, 'Forgot it? Use recovery key');
    await tester.pumpAndSettle();
    expect(find.text('Open with your recovery key'), findsOneWidget);
  });

  group('layout (handoff hard rules)', () {
    for (final lang in ['en', 'tl']) {
      for (final width in [360.0, 390.0]) {
        testWidgets('at $width dp, 1.3x, $lang, with hint and wait', (
          tester,
        ) async {
          await tester.runAsync(() => seed(hint: 'a longer hint to wrap'));
          for (var i = 0; i < 5; i++) {
            h.lock.recordFailure();
          }
          await pumpUnlock(tester, width: width, scale: 1.3, lang: lang);
          await tester.enterText(find.byType(TextField), 'abc');
          await tester.pump();
          await tapLabel(tester, lang == 'en' ? 'Show password hint' : 'Ipakita ang pahiwatig');
          expect(tester.takeException(), isNull);
          expectLabelledAndBigEnough(tester);
        });
      }
    }
  });
}

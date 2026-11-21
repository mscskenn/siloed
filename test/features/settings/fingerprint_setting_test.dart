import 'package:dockeeper/core/security/biometric_unlock.dart';
import 'package:dockeeper/features/settings/fingerprint_setting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_helpers.dart';

void main() {
  late Harness h;

  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  /// An unlocked session (the setting lives behind the lock screen).
  Future<void> seedUnlocked() async {
    await h.seed();
    await h.session.unlock(testPassword);
  }

  Future<void> pumpRow(
    WidgetTester tester, {
    double width = 360,
    double scale = 1.0,
    String lang = 'en',
  }) async {
    await pumpScreen(
      tester,
      Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: FingerprintSetting(session: h.session),
        ),
      ),
      width: width,
      textScale: scale,
      lang: lang,
    );
    await settleIo(tester);
  }

  final row = find.text('Unlock with fingerprint');
  bool switchOn(WidgetTester tester) =>
      tester.widget<Switch>(find.byType(Switch)).value;

  Future<void> openDialog(WidgetTester tester) async {
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(
      find.text('Type your master password to turn on fingerprint unlock'),
      findsOneWidget,
    );
  }

  testWidgets('shows the row with the switch off', (tester) async {
    await tester.runAsync(seedUnlocked);
    await pumpRow(tester);
    expect(row, findsOneWidget);
    expect(switchOn(tester), isFalse);
  });

  testWidgets('hidden when the phone cannot do it and it is off', (
    tester,
  ) async {
    await tester.runAsync(seedUnlocked);
    h.biometric.available = false;
    await pumpRow(tester);
    expect(row, findsNothing);
    expect(find.byType(Switch), findsNothing);
  });

  testWidgets('shown when it is on even if the phone now says unavailable '
      '(so it can be turned off)', (tester) async {
    await tester.runAsync(() async {
      await seedUnlocked();
      await h.session.enableFingerprint(testPassword);
    });
    h.biometric.available = false;
    await pumpRow(tester);
    expect(row, findsOneWidget);
    expect(switchOn(tester), isTrue);
  });

  group('turning on', () {
    testWidgets('asks for the master password; the right one turns it on', (
      tester,
    ) async {
      await tester.runAsync(seedUnlocked);
      await pumpRow(tester);
      await openDialog(tester);
      expect(isEnabled(tester, 'Turn on'), isFalse, reason: 'nothing typed');
      await typeInto(tester, 'Master password', testPassword);
      expect(isEnabled(tester, 'Turn on'), isTrue);
      await tapLabel(tester, 'Turn on');
      await waitFor(tester, () => find.byType(Dialog).evaluate().isEmpty);
      await tester.pumpAndSettle();
      expect(h.session.fingerprintEnabled, isTrue);
      expect(find.text('Type your master password to turn on fingerprint unlock'), findsNothing);
      expect(switchOn(tester), isTrue);
      expect(h.biometric.enableCalls, 1);
      expect(h.biometric.hasStoredKey, isTrue);
    });

    testWidgets('the password input is a real password input', (tester) async {
      await tester.runAsync(seedUnlocked);
      await pumpRow(tester);
      await openDialog(tester);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.obscureText, isTrue);
      expect(field.enableIMEPersonalizedLearning, isFalse);
      expect(field.enableSuggestions, isFalse);
      expect(field.autocorrect, isFalse);
    });

    testWidgets('a wrong password says so, stores nothing, keeps the switch off', (
      tester,
    ) async {
      await tester.runAsync(seedUnlocked);
      await pumpRow(tester);
      await openDialog(tester);
      await typeInto(tester, 'Master password', 'not the password');
      await tapLabel(tester, 'Turn on');
      await waitIdle(tester);
      await waitFor(tester, () => find.text("That password isn't right.").evaluate().isNotEmpty);
      expect(h.biometric.enableCalls, 0);
      expect(h.biometric.hasStoredKey, isFalse);
      expect(h.session.fingerprintEnabled, isFalse);
      expect(h.lock.failedAttempts, 0);
      // The dialog stays open and can be tried again.
      expect(find.text('Turn on'), findsOneWidget);
    });

    testWidgets('no fingerprint enrolled: says to add one first', (
      tester,
    ) async {
      await tester.runAsync(seedUnlocked);
      h.biometric.enableError = const FingerprintNotSetUp();
      await pumpRow(tester);
      await openDialog(tester);
      await typeInto(tester, 'Master password', testPassword);
      await tapLabel(tester, 'Turn on');
      await waitFor(
        tester,
        () => find
            .text("Add a fingerprint in the phone's settings first.")
            .evaluate()
            .isNotEmpty,
      );
      expect(h.session.fingerprintEnabled, isFalse);
      expect(switchOn(tester), isFalse);
    });

    testWidgets('closing the system prompt leaves it off and closes the dialog', (
      tester,
    ) async {
      await tester.runAsync(seedUnlocked);
      h.biometric.enableError = const FingerprintCancelled();
      await pumpRow(tester);
      await openDialog(tester);
      await typeInto(tester, 'Master password', testPassword);
      await tapLabel(tester, 'Turn on');
      await waitFor(
        tester,
        () => find.text('Turn on').evaluate().isEmpty,
      );
      await tester.pumpAndSettle();
      expect(switchOn(tester), isFalse);
      expect(h.session.fingerprintEnabled, isFalse);
    });

    testWidgets('Cancel closes the dialog without a change', (tester) async {
      await tester.runAsync(seedUnlocked);
      await pumpRow(tester);
      await openDialog(tester);
      await tapLabel(tester, 'Cancel');
      await tester.pumpAndSettle();
      expect(find.text('Turn on'), findsNothing);
      expect(switchOn(tester), isFalse);
      expect(h.biometric.enableCalls, 0);
    });
  });

  testWidgets('turning off is immediate, with no dialog', (tester) async {
    await tester.runAsync(() async {
      await seedUnlocked();
      await h.session.enableFingerprint(testPassword);
    });
    await pumpRow(tester);
    expect(switchOn(tester), isTrue);
    await tester.tap(find.byType(Switch));
    await waitFor(tester, () => !h.session.fingerprintEnabled);
    await tester.pumpAndSettle();
    expect(switchOn(tester), isFalse);
    expect(find.byType(Dialog), findsNothing);
    expect(h.biometric.hasStoredKey, isFalse);
  });

  group('layout (handoff hard rules)', () {
    for (final lang in ['en', 'tl']) {
      for (final width in [360.0, 390.0]) {
        testWidgets('row at $width dp, 1.3x, $lang', (tester) async {
          await tester.runAsync(seedUnlocked);
          await pumpRow(tester, width: width, scale: 1.3, lang: lang);
          expect(find.byType(Switch), findsOneWidget);
          expect(tester.takeException(), isNull);
          expectLabelledAndBigEnough(tester);
        });

        testWidgets('dialog at $width dp, 1.3x, $lang, with an error', (
          tester,
        ) async {
          await tester.runAsync(seedUnlocked);
          await pumpRow(tester, width: width, scale: 1.3, lang: lang);
          await tester.tap(find.byType(InkWell).first);
          await tester.pumpAndSettle();
          expect(find.byType(Dialog), findsOneWidget);
          await tester.enterText(find.byType(TextField), 'nope');
          await tester.pump();
          await tester.tap(find.byType(FilledButton));
          await settleIo(tester);
          await settleIo(tester);
          expect(tester.takeException(), isNull);
          expectLabelledAndBigEnough(tester);
        });
      }
    }
  });
}

import 'dart:async';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/security/biometric_unlock.dart';
import 'package:dockeeper/features/unlock/fingerprint_section.dart';
import 'package:dockeeper/features/unlock/unlock_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_helpers.dart';

void main() {
  late Harness h;

  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  /// A vault with fingerprint unlock turned on, left locked.
  Future<void> seedWithFingerprint() async {
    await h.seed();
    await h.session.unlock(testPassword);
    await h.session.enableFingerprint(testPassword);
    h.session.lock();
    h.biometric.enableCalls = 0;
    h.biometric.unlockCalls = 0;
  }

  Future<void> pumpUnlock(
    WidgetTester tester, {
    double width = 360,
    double scale = 1.0,
    String lang = 'en',
  }) async {
    await pumpScreen(
      tester,
      UnlockScreen(session: h.session, lock: h.lock),
      width: width,
      textScale: scale,
      lang: lang,
    );
    // The availability check and the automatic prompt run after the first
    // frames; the unlock itself does real file I/O.
    await settleIo(tester);
  }

  final fingerprintButton = find.byType(FingerprintSection);

  group('when it is shown', () {
    testWidgets('on, available: the big button and the "or" divider show', (
      tester,
    ) async {
      await tester.runAsync(seedWithFingerprint);
      h.biometric.scriptedUnlocks.add(null); // the automatic prompt is cancelled
      await pumpUnlock(tester);
      expect(fingerprintButton, findsOneWidget);
      expect(find.text('Use fingerprint'), findsOneWidget);
      expect(find.text('Touch the sensor on the phone'), findsOneWidget);
      expect(find.text('or'), findsOneWidget);
      expect(find.text('Master password'), findsOneWidget);
    });

    testWidgets('the whole card is one 48 dp button with one label', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.runAsync(seedWithFingerprint);
      h.biometric.scriptedUnlocks.add(null);
      await pumpUnlock(tester);
      expect(
        find.bySemanticsLabel('Use fingerprint. Touch the sensor on the phone'),
        findsOneWidget,
      );
      final size = tester.getSize(
        find.descendant(of: fingerprintButton, matching: find.byType(InkWell)),
      );
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
      handle.dispose();
    });

    testWidgets('off: no button and no automatic prompt', (tester) async {
      await tester.runAsync(h.seed);
      await pumpUnlock(tester);
      expect(fingerprintButton, findsNothing);
      expect(find.text('or'), findsNothing);
      expect(h.biometric.unlockCalls, 0);
    });

    testWidgets('on but not available on this phone: no button, no prompt', (
      tester,
    ) async {
      await tester.runAsync(seedWithFingerprint);
      h.biometric.available = false;
      await pumpUnlock(tester);
      expect(fingerprintButton, findsNothing);
      expect(h.biometric.unlockCalls, 0);
    });
  });

  group('the prompt', () {
    testWidgets('starts by itself exactly once and a success opens the vault', (
      tester,
    ) async {
      await tester.runAsync(seedWithFingerprint);
      await pumpUnlock(tester);
      await waitFor(tester, () => h.session.isUnlocked);
      expect(h.biometric.unlockCalls, 1);
    });

    testWidgets('a cancel leaves the app locked with the password field usable; '
        'it does not start again by itself', (tester) async {
      await tester.runAsync(seedWithFingerprint);
      h.biometric.scriptedUnlocks.add(null);
      await pumpUnlock(tester);
      expect(h.biometric.unlockCalls, 1);
      expect(h.session.isUnlocked, isFalse);
      expect(fingerprintButton, findsOneWidget);

      // More frames and a rebuild (typing) never start it again.
      await typeInto(tester, 'Master password', 'abc');
      await tester.pump(const Duration(seconds: 2));
      await settleIo(tester);
      expect(h.biometric.unlockCalls, 1);
      expect(isEnabled(tester, 'Unlock'), isTrue);

      // The password still works.
      await typeInto(tester, 'Master password', testPassword);
      await tapLabel(tester, 'Unlock');
      await waitFor(tester, () => h.session.isUnlocked);
    });

    testWidgets('tapping the button starts it again', (tester) async {
      await tester.runAsync(seedWithFingerprint);
      h.biometric.scriptedUnlocks.add(null);
      await pumpUnlock(tester);
      expect(h.biometric.unlockCalls, 1);
      await tester.tap(fingerprintButton);
      await waitFor(tester, () => h.session.isUnlocked);
      expect(h.biometric.unlockCalls, 2);
    });

    testWidgets('while it is open the button and Unlock are disabled', (
      tester,
    ) async {
      await tester.runAsync(seedWithFingerprint);
      final gate = Completer<void>();
      h.biometric.unlockGate = gate.future;
      await pumpUnlock(tester);
      await typeInto(tester, 'Master password', testPassword);
      expect(h.biometric.unlockCalls, 1, reason: 'the prompt is open');
      expect(isEnabled(tester, 'Unlock'), isFalse);
      expect(
        tester
            .widget<InkWell>(
              find.descendant(
                of: fingerprintButton,
                matching: find.byType(InkWell),
              ),
            )
            .onTap,
        isNull,
      );
      await tester.tap(fingerprintButton, warnIfMissed: false);
      expect(h.biometric.unlockCalls, 1, reason: 'no second prompt');
      gate.complete();
      await waitFor(tester, () => h.session.isUnlocked);
    });

    testWidgets('FingerprintKeyGone: section hidden, notice shown, password '
        'still unlocks', (tester) async {
      await tester.runAsync(seedWithFingerprint);
      h.biometric.scriptedUnlocks.add(const FingerprintKeyGone());
      await pumpUnlock(tester);
      await waitFor(
        tester,
        () => !h.session.fingerprintEnabled && h.session.fingerprintWasTurnedOff,
      );
      await waitFor(tester, () => find.byType(FingerprintSection).evaluate().isEmpty);
      await settleIo(tester);
      expect(h.session.fingerprintEnabled, isFalse);
      expect(fingerprintButton, findsNothing);
      expect(find.text('or'), findsNothing);
      expect(
        find.text(
          'Fingerprint unlock was turned off because the fingerprints on '
          'this phone changed. Use your password, then turn it on again in '
          'Settings.',
        ),
        findsOneWidget,
      );
      expect(h.biometric.unlockCalls, 1);
      expect(h.session.isUnlocked, isFalse);
      // The notice does not block the password.
      await typeInto(tester, 'Master password', testPassword);
      await tapLabel(tester, 'Unlock');
      await waitFor(tester, () => h.session.isUnlocked);
      expect(h.session.fingerprintWasTurnedOff, isFalse);
    });

    testWidgets('a stored key that no longer opens the vault is handled the '
        'same way', (tester) async {
      await tester.runAsync(seedWithFingerprint);
      h.biometric.scriptedUnlocks.add(SecretKey(List<int>.filled(32, 5)));
      await pumpUnlock(tester);
      await waitFor(
        tester,
        () => !h.session.fingerprintEnabled && h.session.fingerprintWasTurnedOff,
      );
      await waitFor(tester, () => find.byType(FingerprintSection).evaluate().isEmpty);
      await settleIo(tester);
      expect(fingerprintButton, findsNothing);
      expect(find.textContaining('fingerprints on this phone changed'), findsOneWidget);
      expect(h.lock.failedAttempts, 0);
    });

    testWidgets('a fingerprint success while waiting after wrong passwords '
        'is not blocked', (tester) async {
      await tester.runAsync(seedWithFingerprint);
      for (var i = 0; i < 5; i++) {
        h.lock.recordFailure();
      }
      h.biometric.scriptedUnlocks.add(null);
      await pumpUnlock(tester);
      expect(find.text('Too many tries. Wait 30 seconds.'), findsOneWidget);
      await tester.tap(fingerprintButton);
      await waitFor(tester, () => h.session.isUnlocked);
    });
  });

  group('recovery screen', () {
    testWidgets('has the fingerprint button only when the section is shown', (
      tester,
    ) async {
      await tester.runAsync(seedWithFingerprint);
      h.biometric.scriptedUnlocks.add(null);
      await pumpUnlock(tester);
      await tapLabel(tester, 'Forgot it? Use recovery key');
      await tester.pumpAndSettle();
      expect(find.text('Open with your recovery key'), findsOneWidget);
      expect(find.text('Use fingerprint'), findsOneWidget);
    });

    testWidgets('a fingerprint there goes on to the new-password screen', (
      tester,
    ) async {
      await tester.runAsync(seedWithFingerprint);
      h.biometric.scriptedUnlocks.add(null);
      await pumpUnlock(tester);
      await tapLabel(tester, 'Forgot it? Use recovery key');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Use fingerprint'));
      await waitFor(tester, () => h.session.isUnlocked);
      await tester.pumpAndSettle();
      expect(find.text('Choose a new master password'), findsOneWidget);
    });

    testWidgets('no fingerprint button when it is off', (tester) async {
      await tester.runAsync(h.seed);
      await pumpUnlock(tester);
      await tapLabel(tester, 'Forgot it? Use recovery key');
      await tester.pumpAndSettle();
      expect(find.text('Use fingerprint'), findsNothing);
    });
  });

  group('layout (handoff hard rules)', () {
    for (final lang in ['en', 'tl']) {
      for (final width in [360.0, 390.0]) {
        testWidgets('with the section at $width dp, 1.3x, $lang', (
          tester,
        ) async {
          await tester.runAsync(seedWithFingerprint);
          h.biometric.scriptedUnlocks.add(null);
          await pumpUnlock(tester, width: width, scale: 1.3, lang: lang);
          expect(fingerprintButton, findsOneWidget);
          await tester.enterText(find.byType(TextField), 'abc');
          await tester.pump();
          expect(tester.takeException(), isNull);
          expectLabelledAndBigEnough(tester);
        });

        testWidgets('with the "turned off" notice at $width dp, 1.3x, $lang', (
          tester,
        ) async {
          await tester.runAsync(seedWithFingerprint);
          h.biometric.scriptedUnlocks.add(const FingerprintKeyGone());
          await pumpUnlock(tester, width: width, scale: 1.3, lang: lang);
          await waitFor(
            tester,
            () => !h.session.fingerprintEnabled && h.session.fingerprintWasTurnedOff,
          );
          await waitFor(tester, () => find.byType(FingerprintSection).evaluate().isEmpty);
          await settleIo(tester);
          expect(fingerprintButton, findsNothing);
          await tester.enterText(find.byType(TextField), 'abc');
          await tester.pump();
          expect(tester.takeException(), isNull);
          expectLabelledAndBigEnough(tester);
        });
      }
    }
  });
}

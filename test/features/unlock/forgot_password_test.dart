import 'dart:async';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/crypto/recovery_key.dart';
import 'package:dockeeper/core/security/biometric_unlock.dart';
import 'package:dockeeper/features/unlock/forgot_password_screen.dart';
import 'package:dockeeper/features/unlock/new_password_screen.dart';
import 'package:dockeeper/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_helpers.dart';

void main() {
  late Harness h;
  late String recoveryKey;
  late SecretKey dataKey;

  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  Future<void> seed(WidgetTester tester) async {
    final r = await tester.runAsync(h.seed);
    recoveryKey = r!.recoveryKey;
    dataKey = r.dataKey;
  }

  // The forgot screen sits on top of a first route, like in the app.
  Future<void> pumpForgot(
    WidgetTester tester, {
    Future<void> Function()? fingerprint,
    double width = 360,
    double scale = 1.0,
    String lang = 'en',
  }) async {
    setWindow(tester, width: width);
    await tester.pumpWidget(
      testApp(
        lang: lang,
        textScale: scale,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => ForgotPasswordScreen(
                    session: h.session,
                    lock: h.lock,
                    fingerprintUnlock: fingerprint,
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tapLabel(tester, 'open');
    await tester.pumpAndSettle();
  }

  Future<void> submitKey(WidgetTester tester, String text) async {
    await typeInto(tester, 'Recovery key', text);
    await tapLabel(tester, 'Open documents');
    await waitIdle(tester);
  }

  testWidgets('shows title, body and no fingerprint button by default', (
    tester,
  ) async {
    await seed(tester);
    await pumpForgot(tester);
    expect(find.text('Open with your recovery key'), findsOneWidget);
    expect(
      find.text(
        'Type the recovery key you printed or wrote down when you set up the app.',
      ),
      findsOneWidget,
    );
    expect(find.text('Use fingerprint'), findsNothing);
    expect(
      find.text('Capital or small letters, with or without dashes.'),
      findsOneWidget,
    );
    expect(isEnabled(tester, 'Open documents'), isFalse);
  });

  testWidgets('a successful fingerprint leads to the new-password screen', (
    tester,
  ) async {
    await seed(tester);
    await pumpForgot(
      tester,
      fingerprint: () => h.session.unlockWithDataKey(dataKey),
    );
    await tapLabel(tester, 'Use fingerprint');
    await waitFor(tester, () => h.session.isUnlocked);
    await tester.pumpAndSettle();
    expect(find.byType(NewPasswordScreen), findsOneWidget);
    expect(find.text('Choose a new master password'), findsOneWidget);
  });

  testWidgets('a cancelled fingerprint stays on the screen', (tester) async {
    await seed(tester);
    await pumpForgot(tester, fingerprint: () async {});
    await tapLabel(tester, 'Use fingerprint');
    await waitIdle(tester);
    expect(find.byType(NewPasswordScreen), findsNothing);
    expect(h.session.isUnlocked, isFalse);
    expect(find.text('Open with your recovery key'), findsOneWidget);
  });

  testWidgets('a fingerprint key that is no longer usable turns the button '
      'into the notice, without counting a failure', (tester) async {
    await seed(tester);
    h.biometric.scriptedUnlocks.add(const FingerprintKeyGone());
    await pumpForgot(tester, fingerprint: h.session.unlockWithFingerprint);
    await tapLabel(tester, 'Use fingerprint');
    await waitIdle(tester);
    expect(find.text('Use fingerprint'), findsNothing);
    expect(find.textContaining('fingerprints on this phone changed'), findsOneWidget);
    expect(h.session.fingerprintWasTurnedOff, isTrue);
    expect(h.lock.failedAttempts, 0);
    expect(find.byType(NewPasswordScreen), findsNothing);
  });

  testWidgets('a key typed in lowercase with dashes and spaces opens the '
      'new-password screen', (tester) async {
    await seed(tester);
    await pumpForgot(tester);
    final typed = recoveryKey.toLowerCase().replaceFirst('-', ' - ');
    await submitKey(tester, typed);
    await waitFor(tester, () => h.session.isUnlocked);
    await tester.pumpAndSettle();
    expect(find.byType(NewPasswordScreen), findsOneWidget);
  });

  testWidgets('a wrong key shows the message and counts one failure', (
    tester,
  ) async {
    await seed(tester);
    await pumpForgot(tester);
    var other = RecoveryKey.generate();
    if (other == recoveryKey) other = RecoveryKey.generate();
    await submitKey(tester, other);
    final msg = tester.widget<Text>(find.text("That recovery key isn't right."));
    expect(msg.style!.color, AppColors.warnInk);
    expect(h.lock.failedAttempts, 1);
    expect(h.session.isUnlocked, isFalse);
  });

  testWidgets('a malformed key says how long it should be, no failure counted', (
    tester,
  ) async {
    await seed(tester);
    await pumpForgot(tester);
    await submitKey(tester, 'ABCD-EFGH');
    expect(
      find.text('A recovery key has 26 letters and numbers.'),
      findsOneWidget,
    );
    expect(h.lock.failedAttempts, 0);
  });

  testWidgets('five wrong keys show the wait and disable the button', (
    tester,
  ) async {
    await seed(tester);
    await pumpForgot(tester);
    for (var i = 0; i < 5; i++) {
      await submitKey(tester, RecoveryKey.generate());
    }
    expect(find.text('Too many tries. Wait 30 seconds.'), findsOneWidget);
    expect(isEnabled(tester, 'Open documents'), isFalse);
    h.now += 31000;
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Too many tries'), findsNothing);
    expect(isEnabled(tester, 'Open documents'), isTrue);
  });

  testWidgets('system back during an attempt does not skip the new-password '
      'screen', (tester) async {
    await seed(tester);
    final release = Completer<void>();
    await pumpForgot(
      tester,
      fingerprint: () async {
        await release.future;
        await h.session.unlockWithDataKey(dataKey);
      },
    );
    await tapLabel(tester, 'Use fingerprint');
    await tester.binding.handlePopRoute(); // gesture while busy
    await tester.pumpAndSettle();
    expect(find.text('Open with your recovery key'), findsOneWidget);
    release.complete();
    await waitFor(tester, () => h.session.isUnlocked);
    await tester.pumpAndSettle();
    expect(find.byType(NewPasswordScreen), findsOneWidget);
  });

  group('new password screen', () {
    Future<void> openNewPassword(WidgetTester tester) async {
      await seed(tester);
      await pumpForgot(
        tester,
        fingerprint: () => h.session.unlockWithDataKey(dataKey),
      );
      await tapLabel(tester, 'Use fingerprint');
      await waitFor(tester, () => h.session.isUnlocked);
      await tester.pumpAndSettle();
    }

    testWidgets('needs 8 characters and a match before saving', (
      tester,
    ) async {
      await openNewPassword(tester);
      expect(isEnabled(tester, 'Save new password'), isFalse);
      await typeInto(tester, 'Master password', 'short77');
      await typeInto(tester, 'Type it again', 'short77');
      expect(isEnabled(tester, 'Save new password'), isFalse);
      await typeInto(tester, 'Master password', 'a brand new one');
      await typeInto(tester, 'Type it again', 'a brand new one!');
      expect(find.text("They don't match yet"), findsOneWidget);
      expect(isEnabled(tester, 'Save new password'), isFalse);
      await typeInto(tester, 'Type it again', 'a brand new one');
      expect(find.text('Both match'), findsOneWidget);
      expect(isEnabled(tester, 'Save new password'), isTrue);
    });

    testWidgets('saving changes the password and leaves the screen', (
      tester,
    ) async {
      await openNewPassword(tester);
      await typeInto(tester, 'Master password', 'a brand new one');
      await typeInto(tester, 'Type it again', 'a brand new one');
      await tapLabel(tester, 'Save new password');
      await waitFor(
        tester,
        () => find.byType(NewPasswordScreen).evaluate().isEmpty,
      );
      await tester.pumpAndSettle();
      expect(h.session.isUnlocked, isTrue);

      // The new password opens a locked session; the old one does not.
      h.session.lock();
      await tester.runAsync(() => h.session.unlock('a brand new one'));
      expect(h.session.isUnlocked, isTrue);
      h.session.lock();
      await tester.runAsync(
        () => expectLater(
          h.session.unlock(testPassword),
          throwsA(isA<Exception>()),
        ),
      );
    });

    testWidgets('Back leaves the old password unchanged', (tester) async {
      await openNewPassword(tester);
      await tapLabel(tester, 'Back');
      await tester.pumpAndSettle();
      expect(find.byType(NewPasswordScreen), findsNothing);
      h.session.lock();
      await tester.runAsync(() => h.session.unlock(testPassword));
      expect(h.session.isUnlocked, isTrue);
    });

    testWidgets('leaves when the app locks meanwhile', (tester) async {
      await openNewPassword(tester);
      h.session.lock();
      await tester.pumpAndSettle();
      expect(find.byType(NewPasswordScreen), findsNothing);
    });
  });

  group('layout (handoff hard rules)', () {
    for (final lang in ['en', 'tl']) {
      for (final width in [360.0, 390.0]) {
        testWidgets('forgot screen at $width dp, 1.3x, $lang', (tester) async {
          await seed(tester);
          await pumpForgot(
            tester,
            fingerprint: () async {},
            width: width,
            scale: 1.3,
            lang: lang,
          );
          await tester.enterText(find.byType(TextField), 'ABCD-EFGH');
          await tester.pump();
          expect(tester.takeException(), isNull);
          expectLabelledAndBigEnough(tester);
        });

        testWidgets('new password screen at $width dp, 1.3x, $lang', (
          tester,
        ) async {
          await seed(tester);
          await pumpForgot(
            tester,
            fingerprint: () => h.session.unlockWithDataKey(dataKey),
            width: width,
            scale: 1.3,
            lang: lang,
          );
          await tester.tap(find.byType(OutlinedButton));
          await waitFor(tester, () => h.session.isUnlocked);
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField).at(0), 'short');
          await tester.pump();
          expect(find.byType(NewPasswordScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
          expectLabelledAndBigEnough(tester);
        });
      }
    }
  });
}

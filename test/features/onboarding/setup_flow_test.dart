import 'package:dockeeper/features/onboarding/recovery_key_screen.dart';
import 'package:dockeeper/features/onboarding/setup_flow.dart';
import 'package:dockeeper/features/common/warn_box.dart';
import 'package:dockeeper/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_helpers.dart';

const _pw = 'sunny morning walk';

void main() {
  late Harness h;

  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  Future<void> pumpSetup(
    WidgetTester tester, {
    double width = 360,
    double scale = 1.0,
    String lang = 'en',
  }) => pumpScreen(
    tester,
    SetupFlow(session: h.session),
    width: width,
    textScale: scale,
    lang: lang,
  );

  Future<void> fillValid(WidgetTester tester, {String? hint}) async {
    await typeInto(tester, 'Master password', _pw);
    await typeInto(tester, 'Type it again', _pw);
    if (hint != null) await typeInto(tester, 'Password hint', hint);
  }

  /// The key as shown: the monospace texts, in order.
  List<String> shownGroups(WidgetTester tester) => [
    for (final t in tester.widgetList<Text>(find.byType(Text)))
      if (t.style?.fontFamily == AppText.monoFont) t.data!,
  ];

  String lastSix(WidgetTester tester) =>
      shownGroups(tester).join().substring(20);

  Future<void> goToKeyScreen(WidgetTester tester) async {
    await fillValid(tester);
    await tapLabel(tester, 'Continue');
    await waitFor(tester, () => find.text('Your recovery key').evaluate().isNotEmpty);
  }

  group('step 1', () {
    testWidgets('a password under 8 characters warns and blocks Continue', (
      tester,
    ) async {
      await pumpSetup(tester);
      await typeInto(tester, 'Master password', 'short77');
      await typeInto(tester, 'Type it again', 'short77');
      final helper = tester.widget<Text>(
        find.text(
          'At least 8 letters. A short sentence you\'ll remember works well.',
        ),
      );
      expect(helper.style!.color, AppColors.warnInk);
      expect(isEnabled(tester, 'Continue'), isFalse);
    });

    testWidgets('exactly 8 characters is enough', (tester) async {
      await pumpSetup(tester);
      await typeInto(tester, 'Master password', 'eight888');
      await typeInto(tester, 'Type it again', 'eight888');
      expect(isEnabled(tester, 'Continue'), isTrue);
    });

    testWidgets('the helper is not a warning before anything is typed', (
      tester,
    ) async {
      await pumpSetup(tester);
      final helper = tester.widget<Text>(
        find.text(
          'At least 8 letters. A short sentence you\'ll remember works well.',
        ),
      );
      expect(helper.style!.color, AppColors.inkMuted);
    });

    testWidgets('a mismatch shows the message and blocks Continue', (
      tester,
    ) async {
      await pumpSetup(tester);
      await typeInto(tester, 'Master password', _pw);
      await typeInto(tester, 'Type it again', '$_pw!');
      expect(find.text("They don't match yet"), findsOneWidget);
      expect(find.text('Both match'), findsNothing);
      expect(isEnabled(tester, 'Continue'), isFalse);
    });

    testWidgets('a match shows "Both match" and enables Continue', (
      tester,
    ) async {
      await pumpSetup(tester);
      await fillValid(tester);
      expect(find.text('Both match'), findsOneWidget);
      expect(isEnabled(tester, 'Continue'), isTrue);
    });

    testWidgets('a hint containing the password blocks Continue (any case)', (
      tester,
    ) async {
      await pumpSetup(tester);
      await fillValid(tester, hint: 'it is SUNNY MORNING walk, really');
      expect(find.text('The hint must not contain the password.'), findsOneWidget);
      expect(find.byType(WarnBox), findsOneWidget);
      expect(isEnabled(tester, 'Continue'), isFalse);

      await typeInto(tester, 'Password hint', 'a walk in the morning');
      expect(find.byType(WarnBox), findsNothing);
      expect(isEnabled(tester, 'Continue'), isTrue);
    });

    testWidgets('the hint helper shows in English', (tester) async {
      await pumpSetup(tester);
      expect(
        find.text(
          "Anyone holding the phone can see the hint. Don't write the password itself.",
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('(optional)', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('the hint helper shows in Tagalog', (tester) async {
      await pumpSetup(tester, lang: 'tl');
      expect(
        find.text(
          'Makikita ng sinumang may hawak ng telepono ang pahiwatig. Huwag isulat dito ang mismong password.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('the language buttons show the current language', (
      tester,
    ) async {
      await pumpSetup(tester);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('Tagalog'), findsOneWidget);
      expect(find.text('Step 1 of 2'), findsOneWidget);
    });

    testWidgets('tapping a language saves it', (tester) async {
      await pumpSetup(tester);
      await tapLabel(tester, 'Tagalog');
      await waitFor(tester, () => h.session.prefs.languageCode == 'tl');
      expect(
        await readEventually(tester, h.file('prefs.json')),
        contains('"tl"'),
      );
    });
  });

  group('step 2', () {
    testWidgets('shows the real key: 26 characters in groups of 4 and a last '
        'group of 2', (tester) async {
      await pumpSetup(tester);
      await goToKeyScreen(tester);
      final groups = shownGroups(tester);
      expect(groups.map((g) => g.length), [4, 4, 4, 4, 4, 4, 2]);
      expect(groups.join(), matches(RegExp(r'^[0-7][0-9A-HJKMNP-TV-Z]{25}$')));
      expect(find.text('Back · Step 2 of 2'), findsOneWidget);
      expect(find.text('Print key'), findsOneWidget);
    });

    testWidgets('Finish setup needs the box ticked AND the key end typed back', (
      tester,
    ) async {
      await pumpSetup(tester);
      await goToKeyScreen(tester);
      expect(isEnabled(tester, 'Finish setup'), isFalse);

      // Only the box.
      await tapLabel(tester, 'I saved the recovery key in a safe place');
      await tester.pump();
      expect(isEnabled(tester, 'Finish setup'), isFalse);

      // Only the type-back (box unticked again).
      await tapLabel(tester, 'I saved the recovery key in a safe place');
      await typeInto(
        tester,
        'Type the last 6 characters of the key',
        lastSix(tester),
      );
      expect(isEnabled(tester, 'Finish setup'), isFalse);

      // Both.
      await tapLabel(tester, 'I saved the recovery key in a safe place');
      await tester.pump();
      expect(isEnabled(tester, 'Finish setup'), isTrue);
    });

    testWidgets('a wrong type-back shows the mismatch and keeps Finish off', (
      tester,
    ) async {
      await pumpSetup(tester);
      await goToKeyScreen(tester);
      await tapLabel(tester, 'I saved the recovery key in a safe place');
      final wrong = lastSix(tester) == 'ZZZZZZ' ? 'YYYYYY' : 'ZZZZZZ';
      await typeInto(tester, 'Type the last 6 characters of the key', wrong);
      final mismatch = tester.widget<Text>(
        find.text("That doesn't match the key above."),
      );
      expect(mismatch.style!.color, AppColors.warnInk);
      expect(isEnabled(tester, 'Finish setup'), isFalse);
    });

    testWidgets('the type-back ignores case, spaces and dashes', (
      tester,
    ) async {
      await pumpSetup(tester);
      await goToKeyScreen(tester);
      final six = lastSix(tester);
      final typed = '${six.substring(0, 3)}- ${six.substring(3)}'
          .toLowerCase();
      await tapLabel(tester, 'I saved the recovery key in a safe place');
      await typeInto(tester, 'Type the last 6 characters of the key', typed);
      expect(
        find.descendant(
          of: find.byType(RecoveryKeyScreen),
          matching: find.text('Both match'),
        ),
        findsOneWidget,
      );
      expect(isEnabled(tester, 'Finish setup'), isTrue);
    });

    testWidgets('Finish setup creates the vault', (tester) async {
      await pumpSetup(tester);
      await goToKeyScreen(tester);
      await tapLabel(tester, 'I saved the recovery key in a safe place');
      await typeInto(
        tester,
        'Type the last 6 characters of the key',
        lastSix(tester),
      );
      await tapLabel(tester, 'Finish setup');
      await waitFor(tester, () => h.session.isUnlocked);
      expect(h.session.hasVault, isTrue);
      expect(find.text('Your recovery key'), findsNothing);
    });

    testWidgets('Back writes no vault; Continue then makes a new key', (
      tester,
    ) async {
      await pumpSetup(tester);
      await goToKeyScreen(tester);
      final first = shownGroups(tester).join();
      await tapLabel(tester, 'Back · Step 2 of 2');
      await tester.pumpAndSettle(); // the key screen has left
      await settleIo(tester);
      expect(h.session.hasVault, isFalse);
      expect(h.file('vault.json').existsSync(), isFalse);
      expect(isEnabled(tester, 'Continue'), isTrue);

      await tapLabel(tester, 'Continue');
      await waitFor(
        tester,
        () => find.text('Your recovery key').evaluate().isNotEmpty,
      );
      expect(shownGroups(tester).join(), isNot(first));
    });

    testWidgets('the system back gesture completes with false and Continue '
        'works again', (tester) async {
      await pumpSetup(tester);
      await goToKeyScreen(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle(); // the key screen has left
      await settleIo(tester);
      expect(h.session.hasVault, isFalse);
      expect(isEnabled(tester, 'Continue'), isTrue);

      // Not stuck: a new attempt works.
      await tapLabel(tester, 'Continue');
      await waitFor(
        tester,
        () => find.text('Your recovery key').evaluate().isNotEmpty,
      );
    });

    testWidgets('the key is plain text: not selectable, never copied', (
      tester,
    ) async {
      final copies = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') copies.add(call);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await pumpSetup(tester);
      await goToKeyScreen(tester);
      expect(find.byType(SelectableText), findsNothing);
      expect(find.byType(SelectionArea), findsNothing);
      expect(find.text('Copy'), findsNothing);
      expect(copies, isEmpty);
    });
  });

  group('layout (handoff hard rules)', () {
    for (final lang in ['en', 'tl']) {
      for (final width in [360.0, 390.0]) {
        testWidgets('step 1 at $width dp, 1.3x, $lang', (tester) async {
          await pumpSetup(tester, width: width, scale: 1.3, lang: lang);
          await tester.enterText(find.byType(TextField).at(2), 'a hint');
          expect(tester.takeException(), isNull);
          expectLabelledAndBigEnough(tester);
        });

        testWidgets('step 2 at $width dp, 1.3x, $lang', (tester) async {
          await pumpSetup(tester, width: width, scale: 1.3, lang: lang);
          await tester.enterText(find.byType(TextField).at(0), _pw);
          await tester.enterText(find.byType(TextField).at(1), _pw);
          await tester.pump();
          await tester.ensureVisible(find.byType(FilledButton));
          await tester.pump();
          await tester.tap(find.byType(FilledButton));
          await waitFor(
            tester,
            () => shownGroups(tester).isNotEmpty,
          );
          expect(tester.takeException(), isNull);
          expectLabelledAndBigEnough(tester);
          // The checkbox is 26 dp.
          final box = tester.getSize(
            find.ancestor(
              of: find.byType(Checkbox),
              matching: find.byType(FittedBox),
            ),
          );
          expect(box.width, closeTo(26, 0.5));
          expect(box.height, closeTo(26, 0.5));
        });
      }
    }
  });
}

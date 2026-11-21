import 'dart:convert';

import 'package:dockeeper/app.dart';
import 'package:dockeeper/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'features/ui_helpers.dart';

const _pw = 'sunny morning walk';

void main() {
  late Harness h;

  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, {Locale? locale}) async {
    setWindow(tester);
    // A new key so a second pump builds a new app (like a restart).
    await tester.pumpWidget(
      DocKeeperApp(
        key: UniqueKey(),
        rootDir: h.root,
        cacheDir: h.cache,
        nowMs: () => h.now,
        kdf: fastKdf,
        runKdf: immediateRunner,
        locale: locale,
      ),
    );
    await tester.pump();
  }

  /// The language in prefs.json once it equals [expected] (the file is
  /// written in the background).
  Future<Object?> savedLanguage(WidgetTester tester, String expected) async {
    Object? value;
    for (var i = 0; i < 100 && value != expected; i++) {
      try {
        final json = jsonDecode(h.file('prefs.json').readAsStringSync());
        value = (json as Map<String, dynamic>)['languageCode'];
      } catch (_) {}
      if (value != expected) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
    }
    return value;
  }

  List<String> shownGroups(WidgetTester tester) => [
    for (final t in tester.widgetList<Text>(find.byType(Text)))
      if (t.style?.fontFamily == AppText.monoFont) t.data!,
  ];

  /// Runs the whole setup through the screens. Returns the shown key.
  Future<String> doSetup(WidgetTester tester) async {
    await typeInto(tester, 'Master password', _pw);
    await typeInto(tester, 'Type it again', _pw);
    await typeInto(tester, 'Password hint', 'a walk');
    await tapLabel(tester, 'Continue');
    await waitFor(
      tester,
      () => find.text('Your recovery key').evaluate().isNotEmpty,
    );
    final key = shownGroups(tester).join();
    await tapLabel(tester, 'I saved the recovery key in a safe place');
    await typeInto(
      tester,
      'Type the last 6 characters of the key',
      key.substring(20),
    );
    await tapLabel(tester, 'Finish setup');
    await waitFor(
      tester,
      () => find.text('Documents').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    return key;
  }

  testWidgets('no vault: the app opens on the setup screen', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));
    expect(find.text('Choose a master password'), findsOneWidget);
  });

  testWidgets('setup ends on the documents screen, unlocked', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));
    await doSetup(tester);
    expect(find.text('Documents'), findsOneWidget);
    expect(find.text('Lock'), findsOneWidget);
    expect(find.text('Your recovery key'), findsNothing);
    expect(h.session.hasVault, isTrue);
  });

  testWidgets('after setup a restart shows the lock screen and never the key '
      'again', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));
    final key = await doSetup(tester);
    await waitIdle(tester);

    await pumpApp(tester, locale: const Locale('en'));
    await tester.pumpAndSettle();
    expect(find.text('Locked. Your documents are safe.'), findsOneWidget);
    expect(find.text('Your recovery key'), findsNothing);
    expect(find.text('Choose a master password'), findsNothing);
    for (final group in [key.substring(0, 4), key.substring(24)]) {
      expect(find.textContaining(group), findsNothing);
    }
  });

  testWidgets('the right password reaches the documents; Lock returns to the '
      'lock screen; a wrong password does not unlock', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));
    await doSetup(tester);
    await tapLabel(tester, 'Lock');
    await tester.pumpAndSettle();
    expect(find.text('Locked. Your documents are safe.'), findsOneWidget);
    expect(find.text('Documents'), findsNothing);

    await typeInto(tester, 'Master password', 'wrong wrong wrong');
    await tapLabel(tester, 'Unlock');
    await waitIdle(tester);
    expect(find.text("That password isn't right."), findsOneWidget);
    expect(find.text('Documents'), findsNothing);

    await typeInto(tester, 'Master password', _pw);
    await tapLabel(tester, 'Unlock');
    await waitFor(tester, () => find.text('Documents').evaluate().isNotEmpty);
    expect(find.text('Locked. Your documents are safe.'), findsNothing);
  });

  testWidgets('the wrong-password counter survives a restart', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));
    await doSetup(tester);
    await tapLabel(tester, 'Lock');
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await typeInto(tester, 'Master password', 'wrong password $i');
      await tapLabel(tester, 'Unlock');
      await waitIdle(tester);
    }
    expect(find.text('Too many tries. Wait 30 seconds.'), findsOneWidget);

    await pumpApp(tester, locale: const Locale('en'));
    await tester.pumpAndSettle();
    expect(find.text('Too many tries. Wait 30 seconds.'), findsOneWidget);
  });

  testWidgets('recovery key (lowercase, dashes) then new password then '
      'documents; the new password unlocks after Lock', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));
    final key = await doSetup(tester);
    await tapLabel(tester, 'Lock');
    await tester.pumpAndSettle();

    await tapLabel(tester, 'Forgot it? Use recovery key');
    await tester.pumpAndSettle();
    final typed = [
      for (var i = 0; i < key.length; i += 4)
        key.substring(i, i + 4 > key.length ? key.length : i + 4),
    ].join('-').toLowerCase();
    await typeInto(tester, 'Recovery key', typed);
    await tapLabel(tester, 'Open documents');
    await waitFor(
      tester,
      () => find.text('Choose a new master password').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();

    await typeInto(tester, 'Master password', 'a different phrase');
    await typeInto(tester, 'Type it again', 'a different phrase');
    await tapLabel(tester, 'Save new password');
    await waitFor(
      tester,
      () => find.text('Choose a new master password').evaluate().isEmpty,
    );
    await tester.pumpAndSettle();
    expect(find.text('Documents'), findsOneWidget);

    await tapLabel(tester, 'Lock');
    await tester.pumpAndSettle();
    await typeInto(tester, 'Master password', 'a different phrase');
    await tapLabel(tester, 'Unlock');
    await waitFor(tester, () => find.text('Documents').evaluate().isNotEmpty);
  });

  testWidgets('language buttons on step 1 switch the text at once and save', (
    tester,
  ) async {
    await pumpApp(tester); // device language: English in tests
    expect(find.text('Choose a master password'), findsOneWidget);

    await tapLabel(tester, 'Tagalog');
    await waitFor(
      tester,
      () => find.text('Pumili ng master password').evaluate().isNotEmpty,
    );
    expect(find.text('Choose a master password'), findsNothing);
    expect(find.text('Hakbang 1 sa 2'), findsOneWidget);
    expect(await savedLanguage(tester, 'tl'), 'tl');

    await tapLabel(tester, 'English');
    await waitFor(
      tester,
      () => find.text('Choose a master password').evaluate().isNotEmpty,
    );
    expect(await savedLanguage(tester, 'en'), 'en');
  });

  testWidgets('the typed passwords survive a language switch', (tester) async {
    await pumpApp(tester);
    await typeInto(tester, 'Master password', _pw);
    await tapLabel(tester, 'Tagalog');
    await waitFor(
      tester,
      () => find.text('Pumili ng master password').evaluate().isNotEmpty,
    );
    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller!.text, _pw);
  });

  testWidgets('a saved language is used after a restart (lock screen too)', (
    tester,
  ) async {
    await pumpApp(tester);
    await doSetup(tester);
    await tester.runAsync(() => h.session.setLanguage('tl'));

    await pumpApp(tester);
    await tester.pumpAndSettle();
    expect(find.text('Naka-lock. Ligtas ang mga dokumento mo.'), findsOneWidget);
  });

  testWidgets('Tagalog works without exceptions and resolves Material '
      'strings', (tester) async {
    await pumpApp(tester, locale: const Locale('tl'));
    expect(find.text('Pumili ng master password'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final context = tester.element(find.byType(Scaffold).first);
    expect(MaterialLocalizations.of(context).okButtonLabel, isNotEmpty);
    expect(Localizations.localeOf(context).languageCode, 'tl');
  });

  testWidgets('the auto-lock timeout from the settings applies after unlock', (
    tester,
  ) async {
    await pumpApp(tester, locale: const Locale('en'));
    await doSetup(tester);
    await waitIdle(tester);
    // 91 s later (default 90 s) the periodic check locks the app.
    h.now += 91000;
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.text('Locked. Your documents are safe.'), findsOneWidget);
  });
}

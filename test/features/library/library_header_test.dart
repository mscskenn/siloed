// Task 18d-1: library header (title, then Settings left and Lock right),
// the Filters button on the search row, the shorter search hint, app name.
import 'dart:io';

import 'package:dockeeper/features/library/active_filter_chip.dart';
import 'package:dockeeper/l10n/app_localizations.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../capture/capture_fakes.dart';
import '../ui_helpers.dart';
import 'library_support.dart';

void main() {
  late LibraryRig rig;

  // The real fonts: the test font is far wider than the app's.
  Future<void> loadFonts() async {
    for (final (family, files) in [
      (
        'AtkinsonHyperlegible',
        ['AtkinsonHyperlegible-Regular.ttf', 'AtkinsonHyperlegible-Bold.ttf'],
      ),
      ('SourceSerif4', ['SourceSerif4-Semibold.ttf']),
    ]) {
      final loader = FontLoader(family);
      for (final file in files) {
        loader.addFont(rootBundle.load('assets/fonts/$file'));
      }
      await loader.load();
    }
  }

  setUp(() => rig = LibraryRig());
  tearDown(() => rig.dispose());

  Future<void> open(
    WidgetTester tester, {
    double width = 360,
    double height = 800,
    double scale = 1.0,
    String lang = 'en',
  }) async {
    await tester.runAsync(loadFonts);
    await tester.runAsync(() async {
      await rig.unlock();
      await rig.seedSample();
    });
    await pumpLibrary(
      tester,
      rig,
      width: width,
      height: height,
      textScale: scale,
      lang: lang,
      camera: (_) => FakeCamera([]),
    );
  }

  Finder settingsBtn(String l) =>
      find.ancestor(of: find.text(l), matching: find.byType(TextButton));
  Finder filtersBtn(String l) => find.ancestor(
    of: find.textContaining(l),
    matching: find.byType(FilledButton),
  );

  for (final lang in ['en', 'tl']) {
    for (final scale in [1.0, 1.3]) {
      for (final width in [360.0, 390.0]) {
        testWidgets('header + filter row: $lang ${scale}x $width dp', (
          tester,
        ) async {
          await open(tester, width: width, scale: scale, lang: lang);
          final l10n = lookupAppLocalizations(Locale(lang));
          expect(find.text(l10n.settings), findsOneWidget);
          final sBtn = settingsBtn(l10n.settings);
          final lBtn = settingsBtn(l10n.lock);
          expect(sBtn, findsOneWidget);
          expect(lBtn, findsOneWidget);
          expect(
            find.descendant(
              of: find.byType(Scaffold),
              matching: find.byType(OutlinedButton),
            ),
            findsNothing,
            reason: 'Lock has no border button any more',
          );
          final title = tester.getRect(find.text(l10n.documentsTitle));
          final s = tester.getRect(sBtn);
          final k = tester.getRect(lBtn);
          expect(title.bottom, lessThanOrEqualTo(s.top + 0.5));
          expect(s.left, closeTo(14, 0.5));
          expect(k.right, closeTo(width - 14, 0.5));
          expect(s.center.dy, closeTo(k.center.dy, 0.5));
          expect(s.height, greaterThanOrEqualTo(47.9));
          expect(k.height, greaterThanOrEqualTo(47.9));
          expect(k.width, greaterThanOrEqualTo(47.9));

          // Filters sits right of the search box on the same row.
          final search = tester.getRect(find.byType(TextField));
          final f = tester.getRect(filtersBtn(l10n.filters));
          expect(f.left, greaterThanOrEqualTo(search.right));
          expect(f.center.dy, closeTo(search.center.dy, 1));
          expect(f.height, greaterThanOrEqualTo(47.9));
          expect(tester.takeException(), isNull);
          expectLabelledAndBigEnough(tester);
        });
      }
    }
  }

  testWidgets('Settings and Lock still work', (tester) async {
    await open(tester);
    await tapLabel(tester, 'Settings');
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    await tapLabel(tester, 'Back');
    await tester.pumpAndSettle();
    await tapLabel(tester, 'Lock');
    expect(rig.h.session.isUnlocked, isFalse);
  });

  testWidgets('at 2.0x the Filters button moves under the search box', (
    tester,
  ) async {
    await open(tester, scale: 2.0);
    final search = tester.getRect(find.byType(TextField));
    final f = tester.getRect(filtersBtn('Filters'));
    expect(f.top, greaterThanOrEqualTo(search.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a filter on: its chip is in the row under the search', (
    tester,
  ) async {
    await open(tester);
    await tapLabel(tester, 'Filters');
    await tester.pumpAndSettle();
    final sheetItem = find.text('Meralco').last;
    await tester.ensureVisible(sheetItem);
    await tester.pump();
    await tester.tap(sheetItem);
    await tester.pump();
    await tester.tapAt(const Offset(180, 20));
    await tester.pumpAndSettle();
    final search = tester.getRect(find.byType(TextField));
    final chip = tester.getRect(find.byType(ActiveFilterChip));
    expect(chip.top, greaterThanOrEqualTo(search.bottom));
    expect(find.text('Filters · 1'), findsOneWidget);
    final f = tester.getRect(filtersBtn('Filters'));
    expect(f.center.dy, closeTo(search.center.dy, 1));
  });

  testWidgets('wide window: no Filters button, search alone', (tester) async {
    await open(tester, width: 900, height: 900);
    expect(filtersBtn('Filters'), findsNothing);
  });

  testWidgets('the hint is one short line', (tester) async {
    await open(tester);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.decoration!.hintText, 'Search words');
    expect(field.decoration!.hintMaxLines, 1);
    expect(field.decoration!.hintStyle!.overflow, TextOverflow.ellipsis);
    expect(find.text('Search words'), findsOneWidget);
  });

  test('the app is named Siloed', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final tl = lookupAppLocalizations(const Locale('tl'));
    expect(en.appTitle, 'Siloed');
    expect(en.appName, 'Siloed');
    expect(en.fingerprintPromptTitle, 'Open Siloed');
    expect(tl.appTitle, 'Siloed');
    expect(tl.appName, 'Siloed');
    expect(tl.fingerprintPromptTitle, 'Buksan ang Siloed');
    expect(en.searchHint, 'Search words');
    expect(tl.searchHint, 'Maghanap ng salita');
    expect(
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
      contains('android:label="Siloed"'),
    );
    for (final f in ['lib/l10n/app_en.arb', 'lib/l10n/app_tl.arb']) {
      expect(File(f).readAsStringSync(), isNot(contains('Document Keeper')));
    }
  });
}

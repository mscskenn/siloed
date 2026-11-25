// Task 17: the library screen on a real unlocked session (rulings 1 to 14).
import 'dart:typed_data';

import 'package:dockeeper/ai/processing_queue.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/library/filter_sheet.dart';
import 'package:dockeeper/features/library/filter_sidebar.dart';
import 'package:dockeeper/features/library/thumbnail_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../capture/capture_fakes.dart';
import '../ui_helpers.dart';
import 'library_support.dart';

void main() {
  late LibraryRig rig;

  setUp(() => rig = LibraryRig());
  tearDown(() => rig.dispose());

  /// An unlocked vault, [seed] saved, the screen pumped and loaded.
  Future<void> open(
    WidgetTester tester, {
    Future<void> Function()? seed,
    double width = 360,
    double height = 800,
    double scale = 1.0,
    String lang = 'en',
    ThumbnailCache? thumbnails,
    void Function(String id)? onOpen,
  }) async {
    await tester.runAsync(() async {
      await rig.unlock();
      await (seed ?? rig.seedSample)();
    });
    await pumpLibrary(
      tester,
      rig,
      width: width,
      height: height,
      textScale: scale,
      lang: lang,
      thumbnails: thumbnails,
      onOpen: onOpen,
      camera: (_) => FakeCamera([]),
    );
  }

  Finder inSheet(Finder f) =>
      find.descendant(of: find.byType(FilterSheet), matching: f);

  Future<void> openSheet(
    WidgetTester tester, [
    String label = 'Filters',
  ]) async {
    await tapLabel(tester, label);
    await tester.pumpAndSettle();
    expect(find.byType(FilterSheet), findsOneWidget);
  }

  /// Taps a row of the sheet; the sheet scrolls, so bring it into view first.
  Future<void> tapIn(WidgetTester tester, String text) async {
    final f = inSheet(find.text(text));
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await tester.pump();
  }

  Future<void> closeSheet(WidgetTester tester) async {
    await tester.tapAt(const Offset(180, 20)); // the dim background
    await tester.pumpAndSettle();
    expect(find.byType(FilterSheet), findsNothing);
  }

  testWidgets('phone: no sidebar; Filters opens a sheet with the years and '
      'the places', (tester) async {
    await open(tester);
    expect(find.byType(FilterSidebar), findsNothing);
    expect(find.text('Filters'), findsOneWidget);
    expect(find.byType(FilterSheet), findsNothing);

    await openSheet(tester);
    // "Dates and Sources" of the plan are "Year" and "Where it came from" in
    // the approved handoff wording.
    expect(inSheet(find.text('Year')), findsOneWidget);
    expect(inSheet(find.text('Where it came from')), findsOneWidget);
    expect(inSheet(find.text('2025 · 3')), findsOneWidget);
    expect(inSheet(find.text('2024 · 2')), findsOneWidget);
    expect(inSheet(find.text('Show 5 documents')), findsOneWidget);
    // Years newest first.
    final y25 = tester.getTopLeft(inSheet(find.text('2025 · 3')));
    final y24 = tester.getTopLeft(inSheet(find.text('2024 · 2')));
    // Same row (left to right) or an earlier row.
    expect(y25.dy < y24.dy || (y25.dy == y24.dy && y25.dx < y24.dx), isTrue);
  });

  testWidgets('2025 then Fung\'s Garment shows only the overlap, with the '
      'labelled counts (rulings 2 and 4)', (tester) async {
    await open(tester);
    await openSheet(tester);

    await tester.tap(inSheet(find.text('2025 · 3')));
    await tester.pump();
    expect(inSheet(find.text('Month in 2025')), findsOneWidget);
    expect(inSheet(find.text('All months')), findsOneWidget);
    expect(inSheet(find.text('Aug · 1')), findsOneWidget);
    expect(inSheet(find.text('Show 3 documents')), findsOneWidget);
    // Places count only the chosen year: Meralco has none in 2025.
    expect(inSheet(find.text('Meralco')), findsNothing);
    expect(inSheet(find.text('Mercury Drug')), findsOneWidget);

    await tapIn(tester, "Fung's Garment");
    expect(inSheet(find.text('Show 2 documents')), findsOneWidget);
    // Years now count only Fung's Garment.
    expect(inSheet(find.text('2025 · 2')), findsOneWidget);
    expect(inSheet(find.text('2024 · 1')), findsOneWidget);
    // The library behind the sheet is already filtered.
    expect(find.text('2 documents · by date on document'), findsOneWidget);

    await tester.tap(inSheet(find.text('Show 2 documents')));
    await tester.pumpAndSettle();
    expect(find.byType(FilterSheet), findsNothing);
    expect(find.text('Filters · 2'), findsOneWidget);
    expect(find.text('2025'), findsOneWidget); // the active chip
    expect(find.text("Fung's Garment"), findsNWidgets(3)); // chip + 2 cards
    expect(find.text('Mercury Drug'), findsNothing);
  });

  testWidgets('a card shows the place, the date in the active basis and the '
      'total (ruling 7)', (tester) async {
    await open(
      tester,
      seed: () async {
        await rig.saveSettings(AppSettings(lastBackupMs: rig.h.now));
        await rig.seedSample();
      },
    );
    expect(find.text('Aug 1, 2025'), findsOneWidget);
    expect(find.text('₱1,450.00'), findsOneWidget);
    expect(find.text('₱980.00'), findsOneWidget);
    expect(find.text('₱120.50'), findsOneWidget);
    expect(find.text('Dec 5, 2024'), findsOneWidget);
    expect(find.text('5 documents · by date on document'), findsOneWidget);
    expect(find.text('Needs checking'), findsNothing);
    // A document without a total has no total line.
    final f3 = find
        .ancestor(of: find.text('Dec 5, 2024'), matching: find.byType(Column))
        .first;
    expect(
      find.descendant(of: f3, matching: textContaining('₱')),
      findsNothing,
    );
  });

  testWidgets('a document without a date shows the day it was added; the '
      '"date added" setting changes every card (ruling 7)', (tester) async {
    await open(
      tester,
      seed: () async {
        await rig.save([
          doc('a', date: ms(2025, 8, 1), added: ms(2026, 2, 2)),
          doc('b', added: ms(2026, 3, 3)),
        ]);
      },
    );
    expect(find.text('Aug 1, 2025'), findsOneWidget);
    expect(find.text('Mar 3, 2026'), findsOneWidget);
    expect(find.text('2 documents · by date on document'), findsOneWidget);
  });

  testWidgets('date added basis from the settings', (tester) async {
    await open(
      tester,
      seed: () async {
        await rig.save([
          doc('a', date: ms(2025, 8, 1), added: ms(2026, 2, 2)),
          doc('b', added: ms(2026, 3, 3)),
        ]);
        await rig.saveSettings(AppSettings(dateBasis: DateBasis.dateAdded));
      },
    );
    expect(find.text('Aug 1, 2025'), findsNothing);
    expect(find.text('Feb 2, 2026'), findsOneWidget);
    expect(find.text('Mar 3, 2026'), findsOneWidget);
    expect(find.text('2 documents · by date added'), findsOneWidget);
  });

  testWidgets('a card that needs its corners checked has the badge', (
    tester,
  ) async {
    await open(
      tester,
      seed: () async {
        await rig.save([
          doc('a', date: ms(2025, 8, 1)),
          doc('b', date: ms(2025, 7, 1), needsCheck: true),
        ]);
      },
    );
    expect(find.text('Needs checking'), findsOneWidget);
  });

  testWidgets('empty library: an invitation and one Add document button '
      '(ruling 13)', (tester) async {
    await open(tester, seed: () async {});
    expect(find.text('No documents yet'), findsOneWidget);
    expect(
      find.text('Take a photo of a receipt or choose one from your phone.'),
      findsOneWidget,
    );
    expect(find.text('Add document'), findsOneWidget);
    expect(find.text('Filters'), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('typing in the search box filters as you type (ruling 6)', (
    tester,
  ) async {
    await open(
      tester,
      seed: () async {
        await rig.save([
          doc('a', source: 'Jollibee', date: ms(2025, 8, 1), ocr: 'burger'),
          doc('b', source: 'Jollibee', date: ms(2025, 7, 1), ocr: 'spaghetti'),
          doc('c', source: 'Meralco', date: ms(2025, 6, 1), ocr: 'bill'),
        ]);
      },
    );
    expect(find.text('3 documents · by date on document'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'jolli');
    await tester.pump();
    expect(find.text('2 documents · by date on document'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'jolli burg');
    await tester.pump();
    expect(find.text('1 document · by date on document'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'pizza');
    await tester.pump();
    expect(find.text('Nothing matches'), findsOneWidget);
    expect(find.text('Clear filters'), findsOneWidget);
  });

  for (final (lang, word, other) in [
    ('tl', 'Resibo', 'Bayarin'),
    ('en', 'Receipt', 'Bill'),
  ]) {
    testWidgets(
      '18a: the search finds the category name in the active language ($lang)',
      (tester) async {
        await open(
          tester,
          lang: lang,
          seed: () async {
            await rig.saveSettings(AppSettings(lastBackupMs: rig.h.now));
            await rig.save([
              doc('a', source: 'Alpha Shop', date: ms(2025, 8, 1)),
              doc('b', source: 'Beta Shop', date: ms(2025, 7, 1))
                ..category = 'bill',
            ]);
          },
        );
        expect(find.text('Alpha Shop'), findsOneWidget);
        expect(find.text('Beta Shop'), findsOneWidget);
        await tester.enterText(find.byType(TextField), word);
        await tester.pump();
        expect(find.text('Alpha Shop'), findsOneWidget);
        expect(find.text('Beta Shop'), findsNothing);
        await tester.enterText(find.byType(TextField), other.toLowerCase());
        await tester.pump();
        expect(find.text('Alpha Shop'), findsNothing);
        expect(find.text('Beta Shop'), findsOneWidget);
      },
    );
  }

  testWidgets(
    '18a: the search box does not let the keyboard learn what is typed',
    (tester) async {
      await open(tester);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.enableIMEPersonalizedLearning, isFalse);
      expect(field.enableSuggestions, isTrue, reason: 'suggestions still work');
    },
  );

  testWidgets('Clear filters at no result clears the words and the filters '
      '(ruling 4)', (tester) async {
    await open(tester);
    await openSheet(tester);
    await tester.tap(inSheet(find.text('2025 · 3')));
    await tester.pump();
    await closeSheet(tester);
    await tester.enterText(find.byType(TextField), 'zebra');
    await tester.pump();
    expect(find.text('Nothing matches'), findsOneWidget);

    await tapLabel(tester, 'Clear filters');
    await tester.pump();
    expect(find.text('Nothing matches'), findsNothing);
    expect(find.text('5 documents · by date on document'), findsOneWidget);
    expect(find.text('Filters'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
  });

  testWidgets('Clear all in the sheet clears year, month and places but '
      'keeps the words; the x on a chip removes one filter (ruling 4)', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'fung');
    await tester.pump();
    await openSheet(tester);
    await tester.tap(inSheet(find.text('2025 · 2')));
    await tester.pump();
    await tester.tap(inSheet(find.text('Aug · 1')));
    await tester.pump();
    await tapIn(tester, "Fung's Garment");
    await closeSheet(tester);
    expect(find.text('Filters · 3'), findsOneWidget);
    expect(find.text('2025'), findsOneWidget);
    expect(find.text('Aug 2025'), findsOneWidget);

    // The x of the month chip: only the month goes (scroll the horizontal row if needed).
    final handle = tester.ensureSemantics();
    final monthChip = find.bySemanticsLabel('Remove Aug 2025');
    await tester.ensureVisible(monthChip);
    await tester.pump();
    await tester.tap(monthChip);
    await tester.pump();
    expect(find.text('Filters · 2'), findsOneWidget);
    expect(find.text('Aug 2025'), findsNothing);
    expect(find.text('2025'), findsOneWidget);

    await openSheet(tester, 'Filters · 2');
    await tester.tap(inSheet(find.text('Clear all')));
    await tester.pump();
    await closeSheet(tester);
    expect(find.text('Filters'), findsOneWidget);
    expect(find.text('2025'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'fung',
    );
    expect(find.text('3 documents · by date on document'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('two places at once match as OR (ruling 1)', (tester) async {
    await open(tester);
    await openSheet(tester);
    await tapIn(tester, 'Mercury Drug');
    await tapIn(tester, 'Meralco');
    // Counts of the places ignore the other places.
    expect(inSheet(find.text('Show 2 documents')), findsOneWidget);
    expect(inSheet(find.text("Fung's Garment")), findsOneWidget);
    await closeSheet(tester);
    expect(find.text('Filters · 2'), findsOneWidget);
    expect(find.text('2 documents · by date on document'), findsOneWidget);
    expect(find.text('Mercury Drug'), findsNWidgets(2)); // chip + card
    expect(find.text('Meralco'), findsNWidgets(2));
  });

  testWidgets('one year at a time; the chosen year again clears it '
      '(ruling 3)', (tester) async {
    await open(tester);
    await openSheet(tester);
    await tester.tap(inSheet(find.text('2025 · 3')));
    await tester.pump();
    await tester.tap(inSheet(find.text('2024 · 2')));
    await tester.pump();
    expect(inSheet(find.text('Month in 2024')), findsOneWidget);
    expect(inSheet(find.text('Month in 2025')), findsNothing);
    // Months newest first.
    final dec = tester.getTopLeft(inSheet(find.text('Dec · 1')));
    final jun = tester.getTopLeft(inSheet(find.text('Jun · 1')));
    expect(dec.dx, lessThan(jun.dx));
    await tester.tap(inSheet(find.text('Dec · 1')));
    await tester.pump();
    await tester.tap(inSheet(find.text('Jun · 1')));
    await tester.pump();
    expect(inSheet(find.text('Show 1 document')), findsOneWidget);
    await tester.tap(inSheet(find.text('2024 · 2')));
    await tester.pump();
    expect(inSheet(find.text('Month in 2024')), findsNothing);
    expect(inSheet(find.text('Show 5 documents')), findsOneWidget);
  });

  testWidgets('the sheet shows the four biggest places and "Show all N '
      'places" opens the rest (handoff 6.5.5)', (tester) async {
    await open(
      tester,
      seed: () async {
        await rig.save([
          for (var i = 0; i < 6; i++)
            for (var k = 0; k <= i; k++)
              doc('s$i-$k', source: 'Place $i', date: ms(2025, 1 + i, 1 + k)),
        ]);
      },
    );
    await openSheet(tester);
    expect(inSheet(find.text('Place 5')), findsOneWidget);
    expect(inSheet(find.text('Place 2')), findsOneWidget);
    expect(inSheet(find.text('Place 1')), findsNothing);
    expect(inSheet(find.text('Place 0')), findsNothing);
    await tester.tap(inSheet(find.text('Show all 6 places')));
    await tester.pump();
    expect(inSheet(find.text('Place 1')), findsOneWidget);
    expect(inSheet(find.text('Place 0')), findsOneWidget);
    expect(inSheet(find.text('Show all 6 places')), findsNothing);
  });

  testWidgets('"Reading documents… (3 left)" follows the queue (ruling 9)', (
    tester,
  ) async {
    await open(tester);
    expect(find.textContaining('Reading documents'), findsNothing);
    rig.queue.emit(const QueueStatus(2, 'f1'));
    await tester.pump();
    expect(find.text('Reading documents… (3 left)'), findsOneWidget);
    rig.queue.emit(const QueueStatus(1, 'f2'));
    await tester.pump();
    expect(find.text('Reading documents… (2 left)'), findsOneWidget);
    rig.queue.emit(const QueueStatus(0, null));
    await tester.pump();
    expect(find.textContaining('Reading documents'), findsNothing);
  });

  testWidgets('a finished job refreshes the picture of a card (ruling 5)', (
    tester,
  ) async {
    late String thumb;
    await open(
      tester,
      seed: () async {
        thumb = await rig.blob(tinyPng);
        await rig.save([doc('a', date: ms(2025, 8, 1))]);
      },
    );
    expect(find.text('Getting ready…'), findsOneWidget);
    expect(find.byType(Image), findsNothing);

    rig.queue.emit(const QueueStatus(0, 'a'));
    await tester.pump();
    await tester.runAsync(() async {
      await rig.docs.update('a', (d) => d.pages.first.thumbBlobId = thumb);
    });
    rig.queue.emit(const QueueStatus(0, null));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await waitFor(tester, () => find.byType(Image).evaluate().isNotEmpty);
    expect(find.text('Getting ready…'), findsNothing);
  });

  testWidgets('pictures are decrypted lazily and dropped when the app locks '
      '(ruling 8)', (tester) async {
    final cache = ThumbnailCache();
    late String thumb;
    await open(
      tester,
      thumbnails: cache,
      seed: () async {
        thumb = await rig.blob(tinyPng);
        await rig.save([doc('a', date: ms(2025, 8, 1), thumb: thumb)]);
      },
    );
    await waitFor(tester, () => cache.contains(thumb));
    expect(cache.length, 1);

    rig.h.session.lock();
    await tester.pump();
    expect(cache.length, 0, reason: 'no decrypted picture after a lock');
  });

  testWidgets('a card without a picture says why, in words (ruling 8)', (
    tester,
  ) async {
    await open(
      tester,
      seed: () async {
        await rig.save([
          doc(
            'pdf',
            source: 'A',
            mime: 'application/pdf',
            date: ms(2025, 5, 1),
          ),
          doc(
            'doc',
            source: 'B',
            mime: 'application/msword',
            date: ms(2025, 4, 1),
          ),
          doc(
            'bad',
            source: 'C',
            processingError: 'boom',
            date: ms(2025, 3, 1),
          ),
          doc('new', source: 'D', date: ms(2025, 2, 1)),
        ]);
      },
    );
    expect(find.text('PDF file'), findsOneWidget);
    expect(find.text('File'), findsOneWidget);
    expect(find.text('No preview'), findsOneWidget);
    expect(find.text('Getting ready…'), findsOneWidget);
  });

  testWidgets('a document that has no name yet shows "No name yet"', (
    tester,
  ) async {
    await open(
      tester,
      seed: () async {
        await rig.save([doc('a', source: '', date: ms(2025, 8, 1))]);
      },
    );
    expect(find.text('No name yet'), findsOneWidget);
  });

  testWidgets('a card that needs checking opens Check the corners for its '
      'first flagged page, and the library reads again after it (ruling 10)', (
    tester,
  ) async {
    await open(
      tester,
      seed: () async {
        final bad = await rig.blob(Uint8List.fromList([1, 2, 3]));
        final good = await rig.blob(jpegOf(300, 400));
        await rig.save([
          doc(
            'chk',
            date: ms(2025, 8, 1),
            pages: [
              DocPage(originalBlobId: bad, originalMime: 'image/jpeg'),
              DocPage(
                originalBlobId: good,
                originalMime: 'image/jpeg',
                needsCornerCheck: true,
              ),
              DocPage(
                originalBlobId: bad,
                originalMime: 'image/jpeg',
                needsCornerCheck: true,
              ),
            ],
          ),
        ]);
      },
    );
    expect(find.text('Needs checking'), findsOneWidget);
    await tester.tap(find.text('Needs checking'));
    await tester.pump();
    await waitFor(
      tester,
      () => find.text('Find the corners').evaluate().isNotEmpty,
    );

    await tapLabel(tester, 'Cancel');
    await tester.pumpAndSettle();
    await settleIo(tester);
    expect(find.text('Documents'), findsOneWidget);
    expect(find.text('Needs checking'), findsOneWidget);
  });

  testWidgets('any other card calls onOpenDocument with its id (ruling 10)', (
    tester,
  ) async {
    final opened = <String>[];
    await open(tester, onOpen: opened.add);
    await tester.tap(find.text('Aug 1, 2025'));
    await tester.pump();
    expect(opened, ['f1']);
  });

  testWidgets('the library reads the documents again after the document '
      'view returns (ruling 5)', (tester) async {
    await open(
      tester,
      onOpen: (id) async {
        // The document view would edit or trash the document meanwhile.
        await rig.docs.moveToTrash(id);
      },
    );
    expect(find.text('5 documents · by date on document'), findsOneWidget);
    await tester.tap(find.text('Aug 1, 2025'));
    await tester.pump();
    await waitFor(
      tester,
      () =>
          find.text('4 documents · by date on document').evaluate().isNotEmpty,
    );
    expect(find.text('Aug 1, 2025'), findsNothing);
  });

  testWidgets('Settings opens the temporary settings screen with the '
      'fingerprint row; Back returns (ruling 11)', (tester) async {
    await open(tester);
    await tapLabel(tester, 'Settings');
    await tester.pumpAndSettle();
    await settleIo(tester);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Back'), findsOneWidget);
    expect(find.text('Unlock with fingerprint'), findsOneWidget);
    await tapLabel(tester, 'Back');
    await tester.pumpAndSettle();
    expect(find.text('Documents'), findsOneWidget);
  });

  testWidgets('Lock asks for confirmation: Cancel stays unlocked, Lock locks', (
    tester,
  ) async {
    await open(tester);
    expect(rig.h.session.isUnlocked, isTrue);
    await tapLabel(tester, 'Lock');
    await tester.pumpAndSettle();
    expect(find.text('Lock Siloed?'), findsOneWidget);
    await tapLabel(tester, 'Cancel');
    await tester.pumpAndSettle();
    expect(rig.h.session.isUnlocked, isTrue);

    await tapLabel(tester, 'Lock');
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Lock')),
    );
    await tester.pumpAndSettle();
    expect(rig.h.session.isUnlocked, isFalse);
  });

  testWidgets('Add document opens the choice sheet (ruling 12)', (
    tester,
  ) async {
    await open(tester);
    await tapLabel(tester, 'Add document');
    await tester.pumpAndSettle();
    expect(find.text('Take a photo'), findsOneWidget);
    expect(find.text('Choose from phone'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    await tapLabel(tester, 'Cancel');
    await tester.pumpAndSettle();
    expect(find.text('Take a photo'), findsNothing);
  });

  testWidgets('wide screen: the sidebar replaces the Filters button, same '
      'contents (ruling 14)', (tester) async {
    await open(tester, width: 900, height: 900);
    expect(find.byType(FilterSidebar), findsOneWidget);
    expect(find.text('Filters · 1'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(FilterSidebar),
        matching: find.text('Filters'),
      ),
      findsOneWidget,
    );
    final side = find.byType(FilterSidebar);
    expect(
      find.descendant(of: side, matching: find.text('Year')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: side, matching: find.text('Where it came from')),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(of: side, matching: find.text('2025 · 3')),
    );
    await tester.pump();
    expect(find.text('3 documents · by date on document'), findsOneWidget);
    expect(
      find.descendant(of: side, matching: find.text('Month in 2025')),
      findsOneWidget,
    );
    // The chosen year is also a chip in the library.
    expect(find.text('2025'), findsOneWidget);
  });

  testWidgets('just under the breakpoint (839 dp) is still the phone layout', (
    tester,
  ) async {
    await open(tester, width: 839, height: 900);
    expect(find.byType(FilterSidebar), findsNothing);
    expect(find.text('Filters'), findsOneWidget);
  });

  for (final lang in ['en', 'tl']) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('fits 360 dp at text scale $scale in $lang, every target is '
          'labelled and at least 48 dp (handoff 2 and 10)', (tester) async {
        await open(
          tester,
          lang: lang,
          scale: scale,
          seed: () async {
            await rig.saveSettings(AppSettings(lastBackupMs: rig.h.now));
            await rig.save([
              doc(
                'a',
                source: 'A very long place name for a repair shop that wraps',
                date: ms(2025, 8, 1),
                total: '123456.00',
                needsCheck: true,
              ),
              doc('b', date: ms(2025, 7, 1)),
              doc('c', source: 'Mercury Drug', date: ms(2024, 7, 1)),
            ]);
          },
        );
        rig.queue.emit(const QueueStatus(2, 'a'));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expectLabelledAndBigEnough(tester);
        for (final b in find.byType(IconButton).evaluate()) {
          expect((b.widget as IconButton).tooltip, isNotNull);
        }

        await tapLabel(tester, lang == 'en' ? 'Filters' : 'Salain');
        // The spinner never settles: pump a fixed time for the sheet to open.
        await tester.pump(const Duration(milliseconds: 600));
        await tester.tap(find.text('2025 · 2').first);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expectLabelledAndBigEnough(tester);
      });
    }
  }

  testWidgets('Tagalog: header, search and result line use the arb wording', (
    tester,
  ) async {
    await open(tester, lang: 'tl');
    expect(find.text('Mga Dokumento'), findsOneWidget);
    expect(find.text('I-lock'), findsOneWidget);
    expect(find.text('Magdagdag ng dokumento'), findsOneWidget);
    expect(find.text('Salain'), findsOneWidget);
    expect(find.text('Maghanap ng salita'), findsOneWidget);
    expect(
      find.text('5 dokumento · ayon sa petsa sa dokumento'),
      findsOneWidget,
    );
    expect(find.text('Ago 1, 2025'), findsOneWidget);
    await openSheet(tester, 'Salain');
    expect(inSheet(find.text('Taon')), findsOneWidget);
    expect(inSheet(find.text('Pinanggalingan')), findsOneWidget);
    expect(inSheet(find.text('Ipakita ang 5 dokumento')), findsOneWidget);
    expect(inSheet(find.text('Alisin lahat')), findsOneWidget);
  });

  for (final lang in ['en', 'tl']) {
    testWidgets(
      'photo cards show page count; PDF and other files omit it ($lang)',
      (tester) async {
        await open(
          tester,
          lang: lang,
          seed: () async {
            await rig.saveSettings(AppSettings(lastBackupMs: rig.h.now));
            await rig.save([
              doc('one', source: 'One Photo', date: ms(2025, 8, 5)),
              doc(
                'five',
                source: 'Five Photos',
                date: ms(2025, 8, 4),
                pages: [
                  for (var i = 0; i < 5; i++)
                    DocPage(
                      originalBlobId: 'orig-five-$i',
                      originalMime: 'image/jpeg',
                    ),
                ],
              ),
              doc(
                'pdf',
                source: 'A PDF',
                date: ms(2025, 8, 3),
                mime: 'application/pdf',
              )..pdfPageCount = 3,
              doc(
                'other',
                source: 'A Word Doc',
                date: ms(2025, 8, 2),
                mime: 'application/octet-stream',
              ),
            ]);
          },
        );
        final oneLabel = lang == 'en' ? '1 page' : '1 pahina';
        final threeLabel = lang == 'en' ? '3 pages' : '3 pahina';
        final fiveLabel = lang == 'en' ? '5 pages' : '5 pahina';
        expect(find.text(oneLabel), findsOneWidget);
        expect(find.text(threeLabel), findsOneWidget);
        expect(find.text(fiveLabel), findsOneWidget);
        // Semantics of photo & PDF cards include their page count; other file omits it.
        final fiveSem = tester.getSemantics(find.byKey(const ValueKey('five')));
        expect(fiveSem.label, contains(fiveLabel));
        final pdfSem = tester.getSemantics(find.byKey(const ValueKey('pdf')));
        expect(pdfSem.label, contains(threeLabel));
        final otherSem = tester.getSemantics(
          find.byKey(const ValueKey('other')),
        );
        expect(otherSem.label, isNot(contains(oneLabel)));
      },
    );
  }
}

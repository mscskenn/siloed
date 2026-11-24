// Task 18b: the document view with a real vault, real documents and real
// AES-GCM blobs.
import 'dart:async';

import 'package:dockeeper/ai/exif_orientation.dart' show readImageSize;
import 'package:dockeeper/ai/processing_queue.dart' show QueueStatus;
import 'package:dockeeper/core/security/clipboard_guard.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/document_view/page_viewer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../capture/capture_fakes.dart' show jpegOf;
import '../library/library_support.dart' show ms, textContaining;
import '../ui_helpers.dart';
import 'document_support.dart';

void main() {
  _pageBoxTests();
  late DocRig rig;

  setUp(() => rig = DocRig());
  tearDown(() => rig.dispose());

  Future<KeeperDocument> stored(WidgetTester tester, String id) =>
      tester.runAsync(() => rig.docs.get(id)).then((v) => v!);

  Future<void> open(
    WidgetTester tester,
    Future<void> Function() seed, {
    String id = 'd1',
    ClipboardGuard? clipboard,
    String lang = 'en',
  }) async {
    await tester.runAsync(() async {
      await rig.unlock();
      await seed();
    });
    await pumpDocument(tester, rig, id, clipboard: clipboard, lang: lang);
  }

  group('what is shown', () {
    testWidgets(
      'the cleaned copy is shown by default, the switch shows the original',
      (tester) async {
        await open(tester, () => rig.addDoc('d1'));
        await waitForPicture(tester);
        final pics = rig.pics['d1']!;
        final shown = shownPictures(tester);
        expect(shown, hasLength(1));
        expect(
          sameBytes(shown.single, pics[0].cleaned),
          isTrue,
          reason: 'the cleaned copy of page 1',
        );
        expect(
          tester.widget<Container>(_viewerBox()).decoration,
          isA<BoxDecoration>().having(
            (d) => d.color,
            'color',
            const Color(0xFFEFE7DA),
          ),
        );

        await tester.tap(find.text('Original photo'));
        await tester.pump();
        // The original comes back as an upright preview made in memory.
        await waitFor(tester, () {
          final s = shownPictures(tester);
          return s.length == 1 && !sameBytes(s.single, pics[0].cleaned);
        });
        expect(
          sameBytes(shownPictures(tester).single, pics[0].original),
          isFalse,
          reason: 'not the stored bytes: an upright JPEG made for the screen',
        );
        expect(
          tester.widget<Container>(_viewerBox()).decoration,
          isA<BoxDecoration>().having(
            (d) => d.color,
            'color',
            const Color(0xFF8C7A63),
          ),
        );

        await tester.tap(find.text('Cleaned copy'));
        await tester.pump();
        await waitFor(
          tester,
          () =>
              shownPictures(tester).length == 1 &&
              sameBytes(shownPictures(tester).single, pics[0].cleaned),
        );
      },
    );

    testWidgets('an original with an EXIF turn is shown upright', (
      tester,
    ) async {
      await open(tester, () => rig.addDoc('d1', pages: 1, orientation: 6));
      await waitForPicture(tester);
      await tester.tap(find.text('Original photo'));
      await tester.pump();
      await waitFor(tester, () {
        final s = shownPictures(tester);
        return s.length == 1 && readImageSize(s.single)?.width == 160;
      });
      final size = readImageSize(shownPictures(tester).single)!;
      // Stored 120 x 160, turned a quarter: 160 x 120 on screen.
      expect((size.width, size.height), (160, 120));
    });

    testWidgets('a HEIC original goes through the decoder first', (
      tester,
    ) async {
      final heic = FakeHeic(jpegOf(40, 30));
      await tester.runAsync(() async {
        await rig.unlock();
        final d = await rig.addDoc('d1', pages: 1);
        await rig.docs.update(
          'd1',
          (x) => x.pages[0].originalMime = 'image/heic',
        );
        expect(d.pages, hasLength(1));
      });
      await pumpDocument(tester, rig, 'd1', heic: heic);
      await waitForPicture(tester);
      await tester.tap(find.text('Original photo'));
      await tester.pump();
      await waitFor(tester, () => heic.calls == 1);
      await waitFor(tester, () {
        final s = shownPictures(tester);
        return s.length == 1 && readImageSize(s.single)?.width == 40;
      });
    });

    testWidgets('pages swipe in order, with the caption of each', (
      tester,
    ) async {
      await open(tester, () => rig.addDoc('d1', pages: 3));
      await waitForPicture(tester);
      final pics = rig.pics['d1']!;
      expect(
        find.text('Page 1 of 3 · swipe for the next page'),
        findsOneWidget,
      );
      expect(sameBytes(shownPictures(tester).single, pics[0].cleaned), isTrue);

      await tester.drag(find.byType(PageView), const Offset(-300, 0));
      await settleView(tester);
      expect(
        find.text('Page 2 of 3 · swipe for the next page'),
        findsOneWidget,
      );
      await waitFor(
        tester,
        () => shownPictures(tester).any((b) => sameBytes(b, pics[1].cleaned)),
      );

      await tester.drag(find.byType(PageView), const Offset(-300, 0));
      await settleView(tester);
      expect(
        find.text('Page 3 of 3'),
        findsOneWidget,
        reason: 'no swipe hint on the last page',
      );
      await waitFor(
        tester,
        () => shownPictures(tester).any((b) => sameBytes(b, pics[2].cleaned)),
      );

      await tester.drag(find.byType(PageView), const Offset(300, 0));
      await settleView(tester);
      expect(
        find.text('Page 2 of 3 · swipe for the next page'),
        findsOneWidget,
      );
    });

    testWidgets('the page box is a labelled button for a screen reader', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester, () => rig.addDoc('d1', pages: 2));
      expect(
        find.bySemanticsLabel(
          'Page 1 of 2 · swipe for the next page. Open full screen',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('one page says "1 page"', (tester) async {
      await open(tester, () => rig.addDoc('d1', pages: 1));
      expect(find.text('1 page'), findsOneWidget);
    });

    testWidgets(
      'a page with no cleaned copy yet says it is getting ready; a failed one says so',
      (tester) async {
        await open(tester, () async {
          await rig.addDoc('d1', pages: 1, processed: false);
        });
        expect(find.text('Getting ready…'), findsOneWidget);
        await tester.runAsync(
          () =>
              rig.docs.update('d1', (d) => d.pages[0].processingError = 'boom'),
        );
        // The job ends: the screen reads the document again.
        rig.queue.emit(const QueueStatus(0, 'd1'));
        rig.queue.emit(const QueueStatus(0, null));
        await waitFor(
          tester,
          () => find.textContaining('could not be made').evaluate().isNotEmpty,
        );
        // The original still shows.
        await tester.tap(find.text('Original photo'));
        await tester.pump();
        await waitForPicture(tester);
      },
    );

    testWidgets(
      'a tap on the pages opens the full-screen view; Close comes back',
      (tester) async {
        await open(tester, () => rig.addDoc('d1', pages: 2));
        await waitForPicture(tester);
        await tester.tap(find.byType(PageView));
        await settleView(tester);
        expect(find.text('Close'), findsOneWidget);
        expect(find.text('Page 1 of 2'), findsOneWidget);
        await waitForPicture(tester);
        await tester.drag(find.byType(PageView), const Offset(-300, 0));
        await settleView(tester);
        expect(find.text('Page 2 of 2'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await settleView(tester);
        expect(find.text('Close'), findsNothing);
        expect(find.text('Words found on it'), findsOneWidget);
      },
    );

    testWidgets('the full-screen view zooms, and swiping works at 1x only', (
      tester,
    ) async {
      await open(tester, () => rig.addDoc('d1', pages: 2));
      await waitForPicture(tester);
      await tester.tap(find.byType(PageView));
      await settleView(tester);
      await waitForPicture(tester);
      // Pinch out at the middle of the screen.
      final centre = tester.getCenter(find.byType(InteractiveViewer));
      final a = await tester.startGesture(
        centre - const Offset(10, 0),
        pointer: 1,
      );
      final b = await tester.startGesture(
        centre + const Offset(10, 0),
        pointer: 2,
      );
      for (var i = 1; i <= 10; i++) {
        await a.moveTo(centre - Offset(10.0 + i * 12, 0));
        await b.moveTo(centre + Offset(10.0 + i * 12, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await a.up();
      await b.up();
      await settleView(tester);
      final scale = tester
          .widget<InteractiveViewer>(find.byType(InteractiveViewer))
          .transformationController!
          .value
          .getMaxScaleOnAxis();
      expect(scale, greaterThan(1.5));
      // Zoomed: a swipe does not turn the page.
      await tester.drag(find.byType(InteractiveViewer), const Offset(-120, 0));
      await settleView(tester);
      expect(find.text('Page 1 of 2'), findsOneWidget);
    });
  });

  group('the date suggestion', () {
    Future<void> openWithSuggestion(
      WidgetTester tester, {
      String iso = '2025-08-01',
      String? text = '8-1-25',
      bool ambiguous = true,
      int? date,
      String lang = 'en',
    }) => open(
      tester,
      () => rig.addDoc(
        'd1',
        date: date,
        suggestedIso: iso,
        suggestedText: text,
        ambiguous: ambiguous,
      ),
      lang: lang,
    );

    testWidgets('it shows what the paper says and does nothing until tapped', (
      tester,
    ) async {
      await openWithSuggestion(tester);
      expect(
        textContaining('The paper says 8-1-25. Is this the date?'),
        findsOneWidget,
      );
      // The raw text is bold.
      final rich = tester.widget<Text>(textContaining('The paper says'));
      final spans = (rich.textSpan! as TextSpan).children!.cast<TextSpan>();
      expect(spans[1].text, '8-1-25');
      expect(spans[1].style?.fontWeight, FontWeight.w700);
      expect(
        find.text('Not set yet'),
        findsOneWidget,
        reason: 'the date row still says so',
      );

      // Ten minutes pass, the app locks and is unlocked again: still nothing.
      rig.h.now += 600000;
      await tester.pump(const Duration(minutes: 10));
      expect((await stored(tester, 'd1')).documentDateMs, isNull);
      await tester.runAsync(() async {
        rig.h.session.lock();
        await rig.h.session.unlock(testPassword);
      });
      await tester.pump();
      expect((await stored(tester, 'd1')).documentDateMs, isNull);
      expect((await stored(tester, 'd1')).suggestedDateIso, '2025-08-01');
    });

    testWidgets('"Use Aug 1, 2025" saves the date and the box goes', (
      tester,
    ) async {
      await openWithSuggestion(tester, ambiguous: false);
      expect(
        find.text('This can be read two ways. Which one is right?'),
        findsNothing,
      );
      await tester.ensureVisible(find.text('Use Aug 1, 2025'));
      await tester.pump();
      await tester.tap(find.text('Use Aug 1, 2025'));
      await tester.pump();
      await waitFor(
        tester,
        () => textContaining('The paper says').evaluate().isEmpty,
      );
      final d = await stored(tester, 'd1');
      expect(d.documentDateMs, DateTime(2025, 8, 1).millisecondsSinceEpoch);
      expect(
        find.text('Aug 1, 2025'),
        findsOneWidget,
        reason: 'the details row',
      );
      expect(find.text('Not set yet'), findsNothing);
    });

    testWidgets(
      'an ambiguous date shows both readings, month-day-year filled',
      (tester) async {
        await openWithSuggestion(tester);
        expect(
          find.text('This can be read two ways. Which one is right?'),
          findsOneWidget,
        );
        final filled = find.widgetWithText(FilledButton, 'Use Aug 1, 2025');
        final other = find.widgetWithText(OutlinedButton, 'Use Jan 8, 2025');
        expect(filled, findsOneWidget);
        expect(other, findsOneWidget);
        expect(
          find.widgetWithText(OutlinedButton, 'Pick another date'),
          findsOneWidget,
        );
        expect(
          tester.getTopLeft(filled).dx,
          lessThan(tester.getTopLeft(other).dx + 400),
        );
        await tester.ensureVisible(other);
        await tester.pump();
        await tester.tap(other);
        await tester.pump();
        await waitFor(
          tester,
          () => textContaining('The paper says').evaluate().isEmpty,
        );
        expect(
          (await stored(tester, 'd1')).documentDateMs,
          DateTime(2025, 1, 8).millisecondsSinceEpoch,
        );
      },
    );

    testWidgets('a second reading in the future is not offered', (
      tester,
    ) async {
      // 3-12-26 read as 12 March 2026; the other reading is 3 December 2026,
      // after the (fake) today of 24 November 2026.
      await openWithSuggestion(tester, iso: '2026-03-12', text: '3-12-26');
      expect(find.text('Use Mar 12, 2026'), findsOneWidget);
      expect(find.textContaining('Use Dec'), findsNothing);
      expect(
        find.text('This can be read two ways. Which one is right?'),
        findsNothing,
      );
    });

    testWidgets('"Pick another date" saves the date picked', (tester) async {
      await openWithSuggestion(tester, ambiguous: false);
      await tester.ensureVisible(find.text('Pick another date'));
      await tester.pump();
      await tester.tap(find.text('Pick another date'));
      await settleView(tester);
      expect(find.text('OK'), findsOneWidget);
      await tester.tap(find.text('15'));
      await tester.pump();
      await tester.tap(find.text('OK'));
      await settleView(tester);
      await waitFor(
        tester,
        () => textContaining('The paper says').evaluate().isEmpty,
      );
      expect(
        (await stored(tester, 'd1')).documentDateMs,
        DateTime(2025, 8, 15).millisecondsSinceEpoch,
      );
    });

    testWidgets('cancelling the picker saves nothing', (tester) async {
      await openWithSuggestion(tester, ambiguous: false);
      await tester.ensureVisible(find.text('Pick another date'));
      await tester.pump();
      await tester.tap(find.text('Pick another date'));
      await settleView(tester);
      await tester.tap(find.text('Cancel'));
      await settleView(tester);
      expect((await stored(tester, 'd1')).documentDateMs, isNull);
      expect(textContaining('The paper says'), findsOneWidget);
    });

    testWidgets('a document made before the text was kept asks without it', (
      tester,
    ) async {
      await openWithSuggestion(tester, text: null);
      expect(
        find.text('A date was read on the paper. Is this the date?'),
        findsOneWidget,
      );
    });

    testWidgets('no box when a date is set, or when nothing was read', (
      tester,
    ) async {
      await open(
        tester,
        () => rig.addDoc(
          'd1',
          date: ms(2025, 3, 3),
          suggestedIso: '2025-08-01',
          suggestedText: '8-1-25',
        ),
      );
      expect(textContaining('The paper says'), findsNothing);
      expect(find.text('Mar 3, 2025'), findsOneWidget);
    });

    testWidgets('no box when nothing was read', (tester) async {
      await open(tester, () => rig.addDoc('d1'));
      expect(textContaining('The paper says'), findsNothing);
      expect(find.text('Not set yet'), findsOneWidget);
    });

    testWidgets('Tagalog months in the buttons', (tester) async {
      await openWithSuggestion(tester, lang: 'tl');
      expect(find.text('Gamitin ang Ago 1, 2025'), findsOneWidget);
      expect(
        textContaining('Nakasulat sa papel: 8-1-25. Ito ba ang petsa?'),
        findsOneWidget,
      );
    });
  });

  group('editing', () {
    testWidgets(
      'the source: suggestions come from other documents, only Save saves',
      (tester) async {
        final handle = tester.ensureSemantics();
        await open(tester, () async {
          await rig.addDoc('d1', pages: 1);
          await rig.addDoc('m1', pages: 1, source: 'Mercury Drug');
          await rig.addDoc('m2', pages: 1, source: 'Mercury Drug');
          await rig.addDoc('e1', pages: 1, source: 'Meralco');
          await rig.addDoc('t1', pages: 1, source: 'Mercado');
          await rig.docs.moveToTrash('t1');
        });
        final before = (await stored(tester, 'd1')).toJson();
        await openSheet(tester, 'Edit From');
        // The input starts with the current name: nothing else contains it.
        expect(find.text('Used before'), findsNothing);
        await tester.enterText(find.byType(TextField), 'mer');
        await tester.pump();
        expect(find.text('Used before'), findsOneWidget);
        await tester.pump();
        final rows = [
          for (final t in ['Mercury Drug', 'Meralco', 'Mercado'])
            find.descendant(
              of: find.byType(BottomSheet),
              matching: find.text(t),
            ),
        ];
        expect(rows[0], findsOneWidget);
        expect(rows[1], findsOneWidget);
        expect(
          rows[2],
          findsNothing,
          reason: 'a trashed document is not a suggestion',
        );
        expect(
          tester.getTopLeft(rows[0]).dy,
          lessThan(tester.getTopLeft(rows[1]).dy),
          reason: 'the most used first',
        );

        await tester.tap(rows[0]);
        await tester.pump();
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Mercury Drug',
        );
        expect(
          (await stored(tester, 'd1')).source,
          "Fung's Garment",
          reason: 'a tap on a suggestion only fills the input',
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await settleView(tester);
        await waitFor(
          tester,
          () => find.text('Mercury Drug').evaluate().length >= 2,
        );
        final after = (await stored(tester, 'd1')).toJson();
        expect(after['source'], 'Mercury Drug');
        expect(
          {...after}..remove('source'),
          {...before}..remove('source'),
          reason: 'nothing else changed',
        );
        handle.dispose();
      },
    );

    testWidgets('cancelling the source keeps it', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, () => rig.addDoc('d1', pages: 1));
      await openSheet(tester, 'Edit From');
      await tester.enterText(find.byType(TextField), 'Something else');
      await tester.pump();
      await tester.tap(find.text('Cancel'));
      await settleView(tester);
      expect((await stored(tester, 'd1')).source, "Fung's Garment");
      handle.dispose();
    });

    testWidgets('an empty source is allowed and reads "Not set yet"', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester, () => rig.addDoc('d1', pages: 1));
      await openSheet(tester, 'Edit From');
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settleView(tester);
      await waitFor(
        tester,
        () => find.text('No name yet').evaluate().isNotEmpty,
      );
      expect((await stored(tester, 'd1')).source, '');
      expect(find.text('Not set yet'), findsWidgets);
      handle.dispose();
    });

    testWidgets(
      'the total is stored without peso sign or commas; a bad one disables Save',
      (tester) async {
        final handle = tester.ensureSemantics();
        await open(tester, () => rig.addDoc('d1', pages: 1));
        final before = (await stored(tester, 'd1')).toJson();
        await openSheet(tester, 'Edit Total');
        expect(find.text('Numbers only, for example 1450.00'), findsOneWidget);
        Finder save() => find.widgetWithText(FilledButton, 'Save');
        for (final bad in ['abc', '-5', '12.3.4', '1e5', '₱']) {
          await tester.enterText(find.byType(TextField), bad);
          await tester.pump();
          await tester.pump();
          expect(
            tester.widget<FilledButton>(save()).onPressed,
            bad == '₱' ? isNotNull : isNull,
            reason: bad,
          );
        }
        await tester.enterText(find.byType(TextField), '₱ 12,345.50');
        await tester.pump();
        await tester.pump();
        expect(tester.widget<FilledButton>(save()).onPressed, isNotNull);
        await tester.tap(save());
        await settleView(tester);
        await waitFor(
          tester,
          () => find.text('₱12,345.50').evaluate().isNotEmpty,
        );
        final after = (await stored(tester, 'd1')).toJson();
        expect(after['total'], '12345.50');
        expect({...after}..remove('total'), {...before}..remove('total'));
        handle.dispose();
      },
    );

    testWidgets('the total can be emptied', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, () => rig.addDoc('d1', pages: 1));
      await openSheet(tester, 'Edit Total');
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settleView(tester);
      await waitFor(tester, () => find.text('₱1,450.00').evaluate().isEmpty);
      expect((await stored(tester, 'd1')).total, '');
      handle.dispose();
    });

    testWidgets('the kind: a tap on a row chooses it and closes', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester, () => rig.addDoc('d1', pages: 1));
      final before = (await stored(tester, 'd1')).toJson();
      await openSheet(tester, 'Edit Kind');
      for (final k in [
        'Receipt',
        'Bill',
        'ID',
        'Warranty',
        'School',
        'Other',
      ]) {
        expect(
          find.descendant(of: find.byType(BottomSheet), matching: find.text(k)),
          findsOneWidget,
          reason: k,
        );
      }
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Bill'),
        ),
      );
      await settleView(tester);
      expect(find.byType(BottomSheet), findsNothing);
      await waitFor(tester, () => find.text('Bill').evaluate().isNotEmpty);
      final after = (await stored(tester, 'd1')).toJson();
      expect(after['category'], 'bill');
      expect({...after}..remove('category'), {...before}..remove('category'));
      handle.dispose();
    });

    testWidgets(
      'a kind the person made is kept in the list; Cancel changes nothing',
      (tester) async {
        final handle = tester.ensureSemantics();
        await open(tester, () => rig.addDoc('d1', pages: 1, category: 'Pets'));
        expect(find.text('Pets'), findsOneWidget);
        await openSheet(tester, 'Edit Kind');
        expect(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('Pets'),
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Cancel'));
        await settleView(tester);
        expect((await stored(tester, 'd1')).category, 'Pets');
        handle.dispose();
      },
    );

    testWidgets('the date: picked in the calendar, never later than today', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester, () => rig.addDoc('d1', pages: 1));
      final before = (await stored(tester, 'd1')).toJson();
      await tapSemantics(tester, 'Edit Date on document');
      await settleView(tester);
      // 28 November 2026 is after the fake today (24 November): it cannot be chosen.
      await tester.tap(find.text('28'));
      await tester.pump();
      await tester.tap(find.text('10'));
      await tester.pump();
      await tester.tap(find.text('OK'));
      await settleView(tester);
      await waitFor(
        tester,
        () => find.text('Nov 10, 2026').evaluate().isNotEmpty,
      );
      final after = (await stored(tester, 'd1')).toJson();
      expect(
        after['documentDateMs'],
        DateTime(2026, 11, 10).millisecondsSinceEpoch,
      );
      expect(
        {...after}..remove('documentDateMs'),
        {...before}..remove('documentDateMs'),
      );
      handle.dispose();
    });

    testWidgets('a day after today is disabled in the picker (no future date)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester, () => rig.addDoc('d1', pages: 1));
      await tapSemantics(tester, 'Edit Date on document');
      await settleView(tester);
      // The picker opens on today (24 November). 28 November is later: tapping
      // it must leave 24 selected, so OK saves today and never the 28th.
      await tester.tap(find.text('28'));
      await tester.pump();
      await tester.tap(find.text('OK'));
      await settleView(tester);
      await waitFor(
        tester,
        () => find.text('Nov 24, 2026').evaluate().isNotEmpty,
      );
      expect(
        (await stored(tester, 'd1')).documentDateMs,
        DateTime(2026, 11, 24).millisecondsSinceEpoch,
      );
      handle.dispose();
    });

    testWidgets(
      'an edit is kept when a job saves its own fields, and the job result is kept',
      (tester) async {
        final handle = tester.ensureSemantics();
        await open(tester, () => rig.addDoc('d1', pages: 1, processed: false));
        // The job writes its fields while the screen still shows the old document.
        await tester.runAsync(
          () => rig.docs.update('d1', (d) {
            d.pages[0].ocrText = 'Read by the job';
            d.suggestedDateIso = '2025-08-01';
            d.suggestedDateText = '8-1-25';
          }),
        );
        await openSheet(tester, 'Edit Total');
        await tester.enterText(find.byType(TextField), '99');
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await settleView(tester);
        await waitFor(tester, () => find.text('₱99.00').evaluate().isNotEmpty);
        final d = await stored(tester, 'd1');
        expect(d.total, '99');
        expect(
          d.pages[0].ocrText,
          'Read by the job',
          reason: 'the edit did not undo the job',
        );
        expect(d.suggestedDateIso, '2025-08-01');
        handle.dispose();
      },
    );

    testWidgets(
      'a job that ends while the screen is open updates it and keeps an edit made before',
      (tester) async {
        final handle = tester.ensureSemantics();
        await open(tester, () => rig.addDoc('d1', pages: 1, processed: false));
        expect(find.text('Still reading this document…'), findsOneWidget);
        await openSheet(tester, 'Edit Total');
        await tester.enterText(find.byType(TextField), '77');
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await settleView(tester);
        await waitFor(tester, () => find.text('₱77.00').evaluate().isNotEmpty);
        // The job finishes.
        final blobs = (await tester.runAsync(
          () async => [
            await rig.vault.blobs.put(rig.pics['d1']![0].thumb),
            await rig.vault.blobs.put(rig.pics['d1']![0].cleaned),
          ],
        ))!;
        // The repository's own queue of updates lives in the clock the screen
        // used, so the job's update is started in it too (as in the real app,
        // where there is only one).
        var written = false;
        unawaited(
          rig.docs
              .update('d1', (d) {
                d.pages[0].thumbBlobId = blobs[0];
                d.pages[0].cleanedBlobId = blobs[1];
                d.pages[0].ocrText = 'Now read';
              })
              .then((_) => written = true),
        );
        await waitFor(tester, () => written);
        rig.queue.emit(const QueueStatus(0, 'd1'));
        rig.queue.emit(const QueueStatus(0, null));
        await tester.pump(const Duration(milliseconds: 400));
        await waitFor(
          tester,
          () => find.text('Now read').evaluate().isNotEmpty,
        );
        expect(find.text('₱77.00'), findsOneWidget);
        expect(find.text('Still reading this document…'), findsNothing);
        handle.dispose();
      },
    );
  });

  group('words found on it', () {
    testWidgets('six lines, then "Show all"', (tester) async {
      final lines = [for (var i = 1; i <= 10; i++) 'Line number $i'];
      await open(
        tester,
        () => rig.addDoc('d1', pages: 1, ocr: [lines.join('\n')]),
      );
      expect(find.textContaining('Line number 6'), findsOneWidget);
      expect(find.textContaining('Line number 7'), findsNothing);
      await tapLabel(tester, 'Show all');
      expect(find.textContaining('Line number 10'), findsOneWidget);
      expect(find.text('Show all'), findsNothing);
    });

    testWidgets(
      'a short text has no "Show all"; the pages are joined with a blank line',
      (tester) async {
        await open(
          tester,
          () => rig.addDoc('d1', ocr: ['First page', 'Second page']),
        );
        expect(find.text('First page\n\nSecond page'), findsOneWidget);
        expect(find.text('Show all'), findsNothing);
      },
    );

    testWidgets(
      'while still reading: the words are not shown and there is no Copy',
      (tester) async {
        await open(tester, () => rig.addDoc('d1', pages: 1, processed: false));
        expect(find.text('Still reading this document…'), findsOneWidget);
        expect(find.text('Copy'), findsNothing);
      },
    );

    testWidgets('read, but nothing found: says so, no Copy', (tester) async {
      await open(tester, () => rig.addDoc('d1', pages: 1, ocr: ['']));
      expect(find.text('No words were found on it.'), findsOneWidget);
      expect(find.text('Copy'), findsNothing);
    });

    testWidgets(
      'Copy puts the whole text on the clipboard; a minute later it is gone',
      (tester) async {
        final log = ClipboardLog()..install();
        addTearDown(log.uninstall);
        final lines = [for (var i = 1; i <= 9; i++) 'Line $i'];
        final guard = ClipboardGuard();
        await open(
          tester,
          () => rig.addDoc('d1', pages: 1, ocr: [lines.join('\n')]),
          clipboard: guard,
        );
        await tapLabel(tester, 'Copy');
        expect(log.written, [
          lines.join('\n'),
        ], reason: 'all nine lines, not only the six shown');
        expect(
          find.text('Copied. It is removed from the clipboard after 1 minute.'),
          findsOneWidget,
        );
        await tester.pump(const Duration(seconds: 59));
        expect(log.written, hasLength(1));
        await tester.pump(const Duration(seconds: 1));
        expect(log.written, [lines.join('\n'), '']);
        expect(guard.pending, isFalse);
      },
    );

    testWidgets('a failing clipboard says "Something went wrong", no crash', (
      tester,
    ) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              throw PlatformException(code: 'unavailable');
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final guard = ClipboardGuard();
      await open(
        tester,
        () => rig.addDoc('d1', pages: 1, ocr: ['One line']),
        clipboard: guard,
      );
      await tapLabel(tester, 'Copy');
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(
        find.text('Something went wrong. Please try again.'),
        findsOneWidget,
      );
      expect(
        find.text('Copied. It is removed from the clipboard after 1 minute.'),
        findsNothing,
      );
      expect(guard.pending, isFalse);
    });
  });

  group('move to trash', () {
    testWidgets('it asks; Cancel keeps the document', (tester) async {
      await open(tester, () => rig.addDoc('d1', pages: 1));
      await tapLabel(tester, 'Move to trash');
      await settleView(tester);
      expect(find.text('Move to trash?'), findsOneWidget);
      expect(
        find.text('You can bring it back from Trash in Settings.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await settleView(tester);
      expect(find.text('Move to trash?'), findsNothing);
      expect((await stored(tester, 'd1')).isTrashed, isFalse);
    });

    testWidgets('the barrier does not trash it either', (tester) async {
      await open(tester, () => rig.addDoc('d1', pages: 1));
      await tapLabel(tester, 'Move to trash');
      await settleView(tester);
      await tester.tapAt(const Offset(5, 5));
      await settleView(tester);
      expect(find.text('Move to trash?'), findsNothing);
      expect((await stored(tester, 'd1')).isTrashed, isFalse);
    });

    testWidgets('confirming moves it to the trash', (tester) async {
      await open(tester, () => rig.addDoc('d1', pages: 1));
      await tapLabel(tester, 'Move to trash');
      await settleView(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Move to trash'),
        ),
      );
      await tester.pump();
      // The dialog closes at once; the record is written a moment later.
      for (var i = 0; i < 100 && !(await stored(tester, 'd1')).isTrashed; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
      final d = await stored(tester, 'd1');
      expect(d.isTrashed, isTrue);
      expect(d.deletedAtMs, rig.h.now);
    });
  });

  group('adjust corners', () {
    testWidgets(
      'it opens the corner screen for the shown page, and Save redoes that page',
      (tester) async {
        await open(tester, () => rig.addDoc('d1', pages: 2));
        await waitForPicture(tester);
        await tester.drag(find.byType(PageView), const Offset(-300, 0));
        await settleView(tester);
        final oldCleaned = (await stored(tester, 'd1')).pages[1].cleanedBlobId;
        await tapLabel(tester, 'Adjust corners');
        await waitFor(
          tester,
          () => find.text('Save corners').evaluate().isNotEmpty,
        );
        await settleView(tester);
        await tester.tap(find.text('Save corners'));
        await tester.pump();
        await waitFor(tester, () => rig.queue.redone.isNotEmpty);
        await settleView(tester);
        final (id, index, corners) = rig.queue.redone.single;
        expect((id, index), ('d1', 1));
        expect(corners, isNotNull);
        // The new copy is written a moment after the call returns.
        for (
          var i = 0;
          i < 100 &&
              (await stored(tester, 'd1')).pages[1].cleanedBlobId == oldCleaned;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
        }
        // The view read the document again: page 2 now shows the NEW cleaned copy.
        final now = await stored(tester, 'd1');
        expect(now.pages[1].cleanedBlobId, isNot(oldCleaned));
        final newBytes = await tester.runAsync(
          () => rig.vault.blobs.get(now.pages[1].cleanedBlobId!),
        );
        await waitFor(
          tester,
          () => shownPictures(tester).any((b) => sameBytes(b, newBytes!)),
        );
        expect(
          find.text('Page 2 of 2'),
          findsOneWidget,
          reason: 'the same page is still shown',
        );
      },
    );

    testWidgets('Cancel on the corner screen changes nothing', (tester) async {
      await open(tester, () => rig.addDoc('d1', pages: 1));
      await tapLabel(tester, 'Adjust corners');
      await waitFor(
        tester,
        () => find.text('Save corners').evaluate().isNotEmpty,
      );
      await settleView(tester);
      await tester.tap(find.text('Cancel').first);
      await settleView(tester);
      expect(rig.queue.redone, isEmpty);
      expect(find.text('Adjust corners'), findsOneWidget);
    });
  });

  testWidgets('a document that is not there says so', (tester) async {
    await tester.runAsync(() => rig.unlock());
    await pumpDocument(tester, rig, 'nope', waitForView: false);
    await waitFor(
      tester,
      () =>
          find.text('This document is no longer there.').evaluate().isNotEmpty,
    );
  });

  testWidgets('a trashed document is not shown', (tester) async {
    await tester.runAsync(() async {
      await rig.unlock();
      await rig.addDoc('d1', pages: 1);
      await rig.docs.moveToTrash('d1');
    });
    await pumpDocument(tester, rig, 'd1', waitForView: false);
    await waitFor(
      tester,
      () =>
          find.text('This document is no longer there.').evaluate().isNotEmpty,
    );
    expect(find.text('Words found on it'), findsNothing);
  });

  testWidgets('the screen does not keep a decrypted document after a lock', (
    tester,
  ) async {
    await open(tester, () => rig.addDoc('d1', pages: 1));
    expect(find.text("Fung's Garment"), findsWidgets);
    await tester.runAsync(() async => rig.h.session.lock());
    await tester.pump();
    expect(find.text("Fung's Garment"), findsNothing);
    expect(find.text('Words found on it'), findsNothing);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('the screen cancels its timers and subscriptions when it goes', (
    tester,
  ) async {
    await open(tester, () => rig.addDoc('d1', pages: 1));
    rig.queue.emit(const QueueStatus(0, 'd1'));
    rig.queue.emit(const QueueStatus(0, null));
    await tester.pumpWidget(const SizedBox());
    // A pending reload timer would fail the test at its end.
    await tester.pump(const Duration(seconds: 1));
  });
}

Finder _viewerBox() => find
    .descendant(of: find.byType(PageViewer), matching: find.byType(Container))
    .first;

void _pageBoxTests() {
  for (final w in [360.0, 390.0]) {
    testWidgets('the page box is 360 dp tall at $w dp wide', (tester) async {
      final rig = DocRig();
      addTearDown(rig.dispose);
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc('d1');
      });
      await pumpDocument(tester, rig, 'd1', width: w, height: 900);
      await waitForPicture(tester);
      expect(tester.getSize(_viewerBox()).height, 360);
      expect(pageBoxHeight, 360);
    });
  }
}

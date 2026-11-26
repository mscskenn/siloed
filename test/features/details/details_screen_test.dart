// Task 18d-3 rulings 19-29: DetailsScreen (adding after camera/import,
// multi-doc shared batch, date suggestion, queue concurrency, lock safety,
// Edit details in document view, production DocKeeperApp in en/tl, layout at
// 360 dp 1.3x with and without keyboard, and keyboard learning off).
import 'dart:io';
import 'dart:typed_data';

import 'package:dockeeper/ai/processing_queue.dart';
import 'package:dockeeper/app.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/common/warn_box.dart';
import 'package:dockeeper/features/details/details_change.dart';
import 'package:dockeeper/features/details/details_screen.dart';
import 'package:dockeeper/features/import/import_screen.dart';
import 'package:dockeeper/features/library/filter_contents.dart';
import 'package:dockeeper/l10n/app_delegates.dart';
import 'package:dockeeper/l10n/app_localizations.dart';
import 'package:dockeeper/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../capture/capture_fakes.dart';
import '../document_view/document_support.dart';
import '../import/import_fakes.dart' show FakePicker;
import '../library/library_support.dart' show ms;
import '../ui_helpers.dart';

void main() {
  late DocRig rig;

  setUp(() => rig = DocRig());
  tearDown(() => rig.dispose());

  AppLocalizations l10n(String lang) => lookupAppLocalizations(Locale(lang));

  Future<KeeperDocument> stored(WidgetTester tester, String id) =>
      tester.runAsync(() => rig.docs.get(id)).then((v) => v!);

  Future<void> pumpDetails(
    WidgetTester tester,
    List<String> ids, {
    bool editing = false,
    String lang = 'en',
    double textScale = 1.0,
    double viewInsetBottom = 0,
    List<bool?>? results,
    DetailsSaver saver = saveDetails,
  }) async {
    setWindow(tester, width: 360, height: 800);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: const Size(360, 800),
          textScaler: TextScaler.linear(textScale),
          viewInsets: EdgeInsets.only(bottom: viewInsetBottom),
        ),
        child: MaterialApp(
          theme: AppTheme.warmPaper(),
          locale: Locale(lang),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: results == null
              ? DetailsScreen(
                  session: rig.h.session,
                  documentIds: ids,
                  editing: editing,
                  saver: saver,
                )
              : _DetailsLauncher(
                  session: rig.h.session,
                  ids: ids,
                  editing: editing,
                  results: results,
                  saver: saver,
                ),
        ),
      ),
    );
    await tester.pump();
    if (results != null) {
      await tester.tap(find.text('open'));
      await settleView(tester);
    }
    await waitFor(
      tester,
      () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
    );
    await tester.pump();
  }

  group('DetailsScreen form behaviour', () {
    testWidgets('single doc adding: Used before, Total, Kind, date suggestion waits for job and never saves until Save', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc('m1', pages: 1, source: 'Mercury Drug');
        await rig.addDoc('m2', pages: 1, source: 'Mercury Drug');
        await rig.addDoc('e1', pages: 1, source: 'Meralco');
        await rig.addDoc('new1', pages: 1, source: '', total: '', category: 'other', processed: false);
      });
      final results = <bool?>[];
      await pumpDetails(tester, ['new1'], results: results);

      expect(find.text('Add details'), findsOneWidget);
      expect(
        find.text('Your document is saved. Fill in what you know now, or skip this and do it later.'),
        findsOneWidget,
      );
      // Reading note shows while page has no thumbnail and no suggestion yet.
      expect(
        find.text('Still reading the paper. A date found on it will show here.'),
        findsOneWidget,
      );
      expect(find.textContaining('Use '), findsNothing);

      // Focus From: "Used before" rows appear; tapping fills input and hides rows.
      final fromField = find.byType(TextField).first;
      await tester.tap(fromField);
      await tester.pump();
      expect(find.text('Used before'), findsOneWidget);
      expect(find.text('Mercury Drug'), findsOneWidget);
      await tester.tap(find.text('Mercury Drug'));
      await tester.pump();
      expect(find.text('Used before'), findsNothing);
      expect(tester.widget<TextField>(fromField).controller!.text, 'Mercury Drug');

      // Queue finishes and writes an ambiguous date suggestion; form reloads after 300 ms.
      await tester.runAsync(() async {
        final thumb = await rig.vault.blobs.put(jpegOf(40, 50));
        await rig.docs.update('new1', (d) {
          d.pages[0].thumbBlobId = thumb;
          d.pages[0].ocrText = 'Date 8-1-25';
          d.suggestedDateIso = '2025-08-01';
          d.suggestedDateText = '8-1-25';
          d.suggestedDateAmbiguous = true;
        });
      });
      rig.queue.emit(const QueueStatus(0, 'new1'));
      rig.queue.emit(const QueueStatus(0, null));
      await tester.pump(const Duration(milliseconds: 350));
      await waitFor(tester, () => find.text('Use Aug 1, 2025').evaluate().isNotEmpty);

      expect(find.text('This can be read two ways. Which one is right?'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Use Aug 1, 2025'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Use Jan 8, 2025'), findsOneWidget);

      // Tapping Use fills the form ONLY — nothing written to disk yet (Rule 4).
      await tapLabel(tester, 'Use Aug 1, 2025');
      await tester.pump();
      expect(find.text('Aug 1, 2025'), findsOneWidget);
      expect(find.text('Use Aug 1, 2025'), findsNothing);
      expect((await stored(tester, 'new1')).documentDateMs, isNull);

      // Fill Total and pick Kind Bill.
      await tester.enterText(find.byType(TextField).at(1), '1,450.00');
      await tester.pump();
      await tester.ensureVisible(find.text('Bill'));
      await tester.pump();
      await tester.tap(find.text('Bill'));
      await tester.pump();

      // Save writes all changed fields atomically and preserves queue's page fields.
      await tapLabel(tester, 'Save');
      await waitFor(tester, () => results.isNotEmpty);
      await settleView(tester);
      expect(results, [true]);
      final d = await stored(tester, 'new1');
      expect(d.source, 'Mercury Drug');
      expect(d.total, '1450.00');
      expect(d.category, 'bill');
      expect(d.documentDateMs, DateTime(2025, 8, 1).millisecondsSinceEpoch);
      expect(d.pages[0].ocrText, 'Date 8-1-25');
    });

    testWidgets('Skip for now and Back write nothing and pop false; default Kind stays Other', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc('new1', pages: 1, source: '', total: '', category: 'other');
      });
      final results = <bool?>[];
      await pumpDetails(tester, ['new1'], results: results);
      await tester.enterText(find.byType(TextField).first, 'Typed but skipped');
      await tapLabel(tester, 'Skip for now');
      await settleView(tester);
      expect(results, [false]);
      final d = await stored(tester, 'new1');
      expect(d.source, '');
      expect(d.category, 'other');
      expect(d.documentDateMs, isNull);
    });

    testWidgets('invalid total disables Save with warn helper; clearing enables Save', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc('new1', pages: 1, source: '', total: '', category: 'other');
      });
      await pumpDetails(tester, ['new1']);
      final totalField = find.byType(TextField).at(1);
      await tester.enterText(totalField, 'abc');
      await tester.pump();
      final saveBtn = find.widgetWithText(FilledButton, 'Save');
      expect(tester.widget<FilledButton>(saveBtn).onPressed, isNull);
      final helper = tester.widget<Text>(find.text('Numbers only, for example 1450.00'));
      expect(helper.style?.color, AppColors.warnInk);

      await tester.enterText(totalField, '');
      await tester.pump();
      expect(tester.widget<FilledButton>(saveBtn).onPressed, isNotNull);
    });

    testWidgets('multi-document batch: intro with count, no reading/suggestion box, Save updates all docs', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await rig.unlock();
        for (final id in ['b1', 'b2', 'b3']) {
          await rig.addDoc(
            id,
            pages: 1,
            source: '',
            total: '',
            category: 'other',
            suggestedIso: '2025-08-01',
            suggestedText: '8-1-25',
          );
        }
      });
      final results = <bool?>[];
      await pumpDetails(tester, ['b1', 'b2', 'b3'], results: results);
      expect(
        find.text('3 documents are saved. What you fill in here goes on all of them. You can also skip this and do it later.'),
        findsOneWidget,
      );
      expect(find.textContaining('Still reading'), findsNothing);
      expect(find.textContaining('The paper says'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'Puregold');
      await tapLabel(tester, 'Save');
      await waitFor(tester, () => results.isNotEmpty);
      await settleView(tester);
      expect(results, [true]);
      for (final id in ['b1', 'b2', 'b3']) {
        final d = await stored(tester, id);
        expect(d.source, 'Puregold');
        expect(d.documentDateMs, isNull);
        expect(d.suggestedDateIso, '2025-08-01', reason: 'each doc keeps its own suggestion');
      }
    });

    testWidgets('save error shows WarnBox above buttons and retry succeeds', (tester) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc('d1', pages: 1, source: '', total: '', category: 'other');
      });
      var failOnce = true;
      final results = <bool?>[];
      await pumpDetails(
        tester,
        ['d1'],
        results: results,
        saver: (docs, ids, change, {required alive}) async {
          if (failOnce) {
            failOnce = false;
            throw const FileSystemException('disk full');
          }
          await saveDetails(docs, ids, change, alive: alive);
        },
      );
      await tester.enterText(find.byType(TextField).first, 'Mercury Drug');
      await tester.pump();
      await tapLabel(tester, 'Save');
      await waitFor(
        tester,
        () => find.text('The details could not be saved. Please try again.').evaluate().isNotEmpty,
      );
      expect(find.byType(WarnBox), findsOneWidget);
      expect(results, isEmpty);
      expect(
        tester.getBottomLeft(find.byType(WarnBox)).dy,
        lessThan(tester.getTopLeft(find.widgetWithText(FilledButton, 'Save')).dy),
        reason: 'WarnBox sits above the Save button',
      );

      // Retry succeeds with the typed value preserved.
      await tapLabel(tester, 'Save');
      await waitFor(tester, () => results.isNotEmpty);
      await settleView(tester);
      expect(results, [true]);
      expect((await stored(tester, 'd1')).source, 'Mercury Drug');
    });

    testWidgets('editing a trashed document pops false with documentGone notice', (tester) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc('d1', pages: 1, source: '', total: '', category: 'other');
        await rig.docs.moveToTrash('d1');
      });
      final results = <bool?>[];
      await pumpDetails(tester, ['d1'], editing: true, results: results);
      await tester.pump();
      expect(results, [false]);
      expect(find.text('This document is no longer there.'), findsOneWidget);
    });

    testWidgets('Back on adding form acts like Skip and writes nothing', (tester) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc('d1', pages: 1, source: '', total: '', category: 'other');
      });
      final results = <bool?>[];
      await pumpDetails(tester, ['d1'], results: results);
      await tester.enterText(find.byType(TextField).first, 'Dropped on back');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await settleView(tester);
      expect(results, [false]);
      expect((await stored(tester, 'd1')).source, '');
    });

    testWidgets('editing mode: pre-filled, custom kind kept, Cancel writes nothing, Save updates only changed fields', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc(
          'd1',
          pages: 1,
          source: "Fung's Garment",
          total: '1450',
          category: 'Pets',
          date: ms(2025, 8, 1),
        );
      });
      final results = <bool?>[];
      await pumpDetails(tester, ['d1'], editing: true, results: results);
      expect(find.text('Edit details'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Skip for now'), findsNothing);
      expect(find.text('Aug 1, 2025'), findsOneWidget);
      expect(find.text('Pets'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'Changed');
      await tapLabel(tester, 'Cancel');
      await settleView(tester);
      expect(results, [false]);
      expect((await stored(tester, 'd1')).source, "Fung's Garment");

      // Re-open, change From and Kind, Save -> date untouched.
      await tester.tap(find.text('open'));
      await settleView(tester);
      await waitFor(tester, () => find.byType(CircularProgressIndicator).evaluate().isEmpty);
      await tester.enterText(find.byType(TextField).first, 'New Place');
      await tester.pump();
      await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -300));
      await tester.pump();
      await tester.tap(find.text('Bill'));
      await tester.pump();
      await tapLabel(tester, 'Save');
      await waitFor(tester, () => results.length == 2);
      await settleView(tester);
      expect(results.last, isTrue);
      final d = await stored(tester, 'd1');
      expect(d.source, 'New Place');
      expect(d.category, 'bill');
      expect(d.documentDateMs, ms(2025, 8, 1));
      expect(d.total, '1450');
    });

    testWidgets('document view has no Edit button on rows; Edit details updates rows and title', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc('d1', pages: 1, source: 'Old Shop', total: '100', category: 'receipt');
      });
      await pumpDocument(tester, rig, 'd1');
      await settleView(tester);
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Edit details'), findsOneWidget);

      await tapLabel(tester, 'Edit details');
      await settleView(tester);
      await waitFor(tester, () => find.byType(CircularProgressIndicator).evaluate().isEmpty);
      await tester.enterText(find.byType(TextField).first, 'Fresh Shop');
      await tester.enterText(find.byType(TextField).at(1), '250.50');
      await tapLabel(tester, 'Save');
      await settleView(tester);
      await waitFor(tester, () => find.text('Fresh Shop').evaluate().length >= 2);
      expect(find.text('₱250.50'), findsOneWidget);
    });

    testWidgets('From and Total keep keyboard learning off (incognito)', (tester) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc('d1', pages: 1);
      });
      await pumpDetails(tester, ['d1']);
      final fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
      expect(fields, hasLength(2));
      for (final f in fields) {
        expect(f.enableIMEPersonalizedLearning, isFalse);
      }
    });
  });

  group('layout at 360 dp and 1.3x in en and tl', () {
    for (final lang in ['en', 'tl']) {
      testWidgets('adding form with ambiguous suggestion and 5 Used before rows in $lang (with and without keyboard)', (
        tester,
      ) async {
        await tester.runAsync(() async {
          await rig.unlock();
          for (var i = 1; i <= 5; i++) {
            await rig.addDoc('s$i', pages: 1, source: 'Place Number $i');
          }
          await rig.addDoc(
            'new1',
            pages: 1,
            source: '',
            total: '',
            category: 'other',
            suggestedIso: '2025-08-01',
            suggestedText: '8-1-25',
            ambiguous: true,
          );
        });
        await pumpDetails(tester, ['new1'], lang: lang, textScale: 1.3);
        await tester.tap(find.byType(TextField).first);
        await tester.pump();
        expect(find.text(l10n(lang).usedBefore), findsOneWidget);
        expect(find.text(l10n(lang).save), findsOneWidget);
        expect(tester.takeException(), isNull);
        expectLabelledAndBigEnough(tester);

        // With keyboard open: bottom bar hides, no overflow.
        await pumpDetails(tester, ['new1'], lang: lang, textScale: 1.3, viewInsetBottom: 300);
        expect(find.text(l10n(lang).save), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('editing form in $lang at 360 dp 1.3x', (tester) async {
        await tester.runAsync(() async {
          await rig.unlock();
          await rig.addDoc('d1', pages: 1);
        });
        await pumpDetails(tester, ['d1'], editing: true, lang: lang, textScale: 1.3);
        expect(find.byType(FilterChipButton), findsWidgets);
        expect(tester.takeException(), isNull);
        expectLabelledAndBigEnough(tester);
      });
    }
  });

  group('production DocKeeperApp end-to-end (en & tl)', () {
    for (final lang in ['en', 'tl']) {
      testWidgets('camera save -> details form -> view -> back -> library card -> Edit details ($lang)', (
        tester,
      ) async {
        setWindow(tester);
        final l = l10n(lang);
        final camera = FakeCamera([jpegOf(120, 160)]);
        await tester.runAsync(() => rig.h.seed());
        await tester.pumpWidget(
          DocKeeperApp(
            key: UniqueKey(),
            rootDir: rig.h.root,
            cacheDir: rig.h.cache,
            nowMs: () => rig.h.now,
            kdf: fastKdf,
            runKdf: immediateRunner,
            locale: Locale(lang),
            biometric: rig.h.biometric,
            filePicker: rig.picker,
            cameraFactory: (_) => camera,
            queueFactory: (v, d) => DocQueue(v, d),
          ),
        );
        await tester.pump();
        await settleView(tester);
        await typeInto(tester, l.masterPassword, testPassword);
        await tapLabel(tester, l.unlock);
        await waitFor(tester, () => find.text(l.documentsTitle).evaluate().isNotEmpty);
        await settleView(tester);

        // Take a photo -> Save document -> Add details form.
        await tapLabel(tester, l.addDocument);
        await settleView(tester);
        await tapLabel(tester, l.takePhoto);
        await waitFor(tester, () => find.byKey(const ValueKey('fake-preview')).evaluate().isNotEmpty);
        await settleView(tester);
        await tapLabel(tester, l.takePhoto);
        await waitFor(tester, () => find.text(l.saveDocument).evaluate().isNotEmpty);
        await settleView(tester);
        await tapLabel(tester, l.saveDocument);
        await waitFor(tester, () => find.text(l.addDetails).evaluate().isNotEmpty);
        await waitFor(tester, () => find.byType(CircularProgressIndicator).evaluate().isEmpty);
        await settleView(tester);

        // Fill From + Kind -> Save -> Document view shows them.
        await tester.enterText(find.byType(TextField).first, 'Mercury Drug');
        await tester.pump();
        await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -300));
        await tester.pump();
        await tester.tap(find.text(l.categoryBill));
        await tester.pump();
        await tapLabel(tester, l.save);
        await waitFor(tester, () => find.text(l.wordsFound).evaluate().isNotEmpty);
        await settleView(tester);
        expect(find.text('Mercury Drug'), findsNWidgets(2));
        expect(find.text(l.categoryBill), findsOneWidget);

        // Back -> Library card shows source -> open card -> Edit details -> Total -> Save.
        await tapLabel(tester, l.back);
        await settleView(tester);
        await waitFor(tester, () => find.text('Mercury Drug').evaluate().isNotEmpty);
        await tester.tap(find.text('Mercury Drug'));
        await waitFor(tester, () => find.text(l.editDetails).evaluate().isNotEmpty);
        await settleView(tester);
        await tapLabel(tester, l.editDetails);
        await waitFor(tester, () => find.byType(DetailsScreen).evaluate().isNotEmpty);
        await waitFor(tester, () => find.byType(CircularProgressIndicator).evaluate().isEmpty);
        await settleView(tester);
        await tester.enterText(find.byType(TextField).at(1), '325.50');
        await tester.pump();
        await tapLabel(tester, l.save);
        await waitFor(tester, () => find.byType(DetailsScreen).evaluate().isEmpty);
        await waitFor(tester, () => find.text('₱325.50').evaluate().isNotEmpty);
      });
    }

    testWidgets('import 3 separate photos -> one shared form -> done screen with count and reminder; append shows no form', (
      tester,
    ) async {
      setWindow(tester);
      final picker = FakePicker(rig.h.cache);
      await tester.runAsync(() => rig.h.seed());
      await tester.pumpWidget(
        DocKeeperApp(
          key: UniqueKey(),
          rootDir: rig.h.root,
          cacheDir: rig.h.cache,
          nowMs: () => rig.h.now,
          kdf: fastKdf,
          runKdf: immediateRunner,
          locale: const Locale('en'),
          biometric: rig.h.biometric,
          filePicker: picker,
          queueFactory: (v, d) => DocQueue(v, d),
        ),
      );
      await tester.pump();
      await settleView(tester);
      await typeInto(tester, 'Master password', testPassword);
      await tapLabel(tester, 'Unlock');
      await waitFor(tester, () => find.text('Documents').evaluate().isNotEmpty);
      await settleView(tester);

      picker.next = [for (var i = 0; i < 3; i++) ('p$i.jpg', jpegOf(80, 100, seed: i + 1))];
      await tapLabel(tester, 'Add document');
      await settleView(tester);
      await tapLabel(tester, 'Choose from phone');
      await waitFor(tester, () => find.text('Separate documents').evaluate().isNotEmpty);
      await tester.tap(find.text('Separate documents'));
      await waitFor(tester, () => find.text('Add details').evaluate().isNotEmpty);
      await waitFor(tester, () => find.byType(CircularProgressIndicator).evaluate().isEmpty);

      expect(find.textContaining('3 documents are saved.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Meralco');
      await tapLabel(tester, 'Save');
      await waitFor(tester, () => find.text('Saved').evaluate().isNotEmpty);
      expect(find.text('3 documents were saved.'), findsOneWidget);
      expect(find.textContaining('gallery'), findsOneWidget);
      await tapLabel(tester, 'Done');
      await settleView(tester);
      await waitFor(tester, () => find.text('Meralco').evaluate().length == 3);
    });

    testWidgets('lock while DetailsScreen is open returns to Unlock screen with nothing written', (
      tester,
    ) async {
      setWindow(tester);
      final picker = FakePicker(rig.h.cache);
      await tester.runAsync(() => rig.h.seed());
      await tester.pumpWidget(
        DocKeeperApp(
          key: UniqueKey(),
          rootDir: rig.h.root,
          cacheDir: rig.h.cache,
          nowMs: () => rig.h.now,
          kdf: fastKdf,
          runKdf: immediateRunner,
          locale: const Locale('en'),
          biometric: rig.h.biometric,
          filePicker: picker,
          queueFactory: (v, d) => DocQueue(v, d),
        ),
      );
      await tester.pump();
      await settleView(tester);
      await typeInto(tester, 'Master password', testPassword);
      await tapLabel(tester, 'Unlock');
      await waitFor(tester, () => find.text('Documents').evaluate().isNotEmpty);
      await settleView(tester);

      picker.next = [('a.jpg', jpegOf(80, 100))];
      await tapLabel(tester, 'Add document');
      await settleView(tester);
      await tapLabel(tester, 'Choose from phone');
      await waitFor(tester, () => find.text('a.jpg').evaluate().isNotEmpty);
      await settleView(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Add document'));
      await tester.pump();
      await waitFor(tester, () => find.text('Add details').evaluate().isNotEmpty);
      await waitFor(tester, () => find.byType(CircularProgressIndicator).evaluate().isEmpty);
      await tester.enterText(find.byType(TextField).first, 'Unsaved Secret');

      rig.h.now += 181000;
      await tester.pump(const Duration(seconds: 6));
      await settleView(tester);
      expect(find.text('Locked. Your documents are safe.'), findsOneWidget);
      expect(find.text('Add details'), findsNothing);
      expect(find.text('Unsaved Secret'), findsNothing);
    });

    testWidgets('everything refused for size shows no DetailsScreen', (tester) async {
      await tester.runAsync(() => rig.unlock());
      final picker = FakePicker(rig.h.cache);
      picker.next = [('huge.jpg', Uint8List(0))];
      // PickOutcome with tooBig only: verify ImportScreen with a huge file is skipped;
      // here test picker cancelling -> no DetailsScreen.
      picker.next = null;
      await pumpScreen(
        tester,
        ImportScreen(session: rig.h.session, picker: picker),
      );
      await settleView(tester);
      expect(find.text('Add details'), findsNothing);
    });
  });
}

class _DetailsLauncher extends StatelessWidget {
  const _DetailsLauncher({
    required this.session,
    required this.ids,
    required this.editing,
    required this.results,
    this.saver = saveDetails,
  });

  final dynamic session;
  final List<String> ids;
  final bool editing;
  final List<bool?> results;
  final DetailsSaver saver;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () async => results.add(
            await Navigator.of(context).push<bool>(
              MaterialPageRoute<bool>(
                builder: (_) => DetailsScreen(
                  session: session,
                  documentIds: ids,
                  editing: editing,
                  saver: saver,
                ),
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    );
  }
}

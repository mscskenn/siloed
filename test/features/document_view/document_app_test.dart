// Task 18b: the document view through the production startup path
// (DocKeeperApp): unlock, a card, the switch, an edit, a suggested date, back,
// move to trash; and the lock while the view and a sheet are open. English and
// Tagalog.
import 'dart:async';

import 'package:dockeeper/ai/processing_queue.dart' show QueueClosedException;
import 'package:dockeeper/app.dart';
import 'package:dockeeper/core/security/clipboard_guard.dart';
import 'package:dockeeper/features/library/library_format.dart';
import 'package:dockeeper/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../library/library_support.dart' show ms;
import '../ui_helpers.dart';
import 'document_support.dart';

void main() {
  late DocRig rig;
  DocQueue? appQueue;

  setUp(() => rig = DocRig());
  tearDown(() => rig.dispose());

  AppLocalizations l10n(String lang) => lookupAppLocalizations(Locale(lang));

  /// Two documents on disk, then the app from a cold start, unlocked by typing
  /// the password.
  Future<void> pumpApp(WidgetTester tester, String lang) async {
    setWindow(tester);
    final l = l10n(lang);
    await tester.runAsync(() async {
      await rig.unlock();
      await rig.addDoc(
        'f1',
        pages: 2,
        date: null,
        suggestedIso: '2025-08-01',
        suggestedText: '8-1-25',
        ambiguous: false,
        added: ms(2026, 11, 21),
      );
      await rig.addDoc(
        'm1',
        pages: 1,
        source: 'Mercury Drug',
        date: ms(2025, 3, 3),
        total: '120.5',
      );
      rig.h.session.lock();
    });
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
        queueFactory: (v, d) => appQueue = DocQueue(v, d),
      ),
    );
    await tester.pump();
    await settleView(tester);
    await typeInto(tester, l.masterPassword, testPassword);
    await tapLabel(tester, l.unlock);
    await waitFor(
      tester,
      () => find.text(l.documentsTitle).evaluate().isNotEmpty,
    );
    await waitFor(
      tester,
      () => find.text("Fung's Garment").evaluate().isNotEmpty,
    );
    await settleView(tester);
  }

  for (final lang in ['en', 'tl']) {
    group('document view in $lang', () {
      testWidgets(
        'a card opens the view; switch, edit the source, accept the date, go back, move to trash',
        (tester) async {
          final l = l10n(lang);
          final locale = Locale(lang);
          final handle = tester.ensureSemantics();
          await pumpApp(tester, lang);

          // Open the card.
          await tester.tap(find.text("Fung's Garment"));
          await tester.pump();
          await waitFor(
            tester,
            () => find.text(l.wordsFound).evaluate().isNotEmpty,
          );
          await settleView(tester);
          await waitForPicture(tester);
          expectLabelledAndBigEnough(tester);
          expect(
            find.text(l.pageXofY(1, 2)).evaluate().isEmpty,
            isTrue,
            reason: 'page 1 shows the swipe hint',
          );
          expect(find.text(l.swipeNext(1, 2)), findsOneWidget);

          // The switch shows the original.
          final cleaned = shownPictures(tester).single;
          await tester.tap(find.text(l.originalPhoto));
          await tester.pump();
          await waitFor(tester, () {
            final s = shownPictures(tester);
            return s.length == 1 && !sameBytes(s.single, cleaned);
          });

          // Edit the source through Edit details.
          await tapLabel(tester, l.editDetails);
          await settleView(tester);
          await waitFor(
            tester,
            () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
          );
          await tester.enterText(find.byType(TextField).first, 'Fung Garments');
          await tester.tap(find.widgetWithText(FilledButton, l.save));
          await settleView(tester);
          await waitFor(
            tester,
            () => find.text('Fung Garments').evaluate().length >= 2,
          );

          // Accept the date read from the paper.
          final aug1 = DateTime(2025, 8, 1).millisecondsSinceEpoch;
          await tapLabel(tester, l.useDate(formatDocDate(locale, aug1)));
          await waitFor(
            tester,
            () =>
                find.text(l.dateSuggestNoText).evaluate().isEmpty &&
                find.textContaining('8-1-25').evaluate().isEmpty,
          );

          // Back: the card has the new source and date.
          await tester.tap(find.text(l.back));
          await settleView(tester);
          await waitFor(
            tester,
            () => find.text('Fung Garments').evaluate().isNotEmpty,
          );
          expect(find.text("Fung's Garment"), findsNothing);
          expect(find.text(formatDocDate(locale, aug1)), findsOneWidget);

          // Open it again and move it to the trash.
          await tester.tap(find.text('Fung Garments'));
          await tester.pump();
          await waitFor(
            tester,
            () => find.text(l.wordsFound).evaluate().isNotEmpty,
          );
          await settleView(tester);
          await tapLabel(tester, l.moveToTrash);
          await settleView(tester);
          expect(find.text(l.trashConfirmTitle), findsOneWidget);
          await tester.tap(
            find.descendant(
              of: find.byType(Dialog),
              matching: find.text(l.moveToTrash),
            ),
          );
          await settleView(tester);
          await waitFor(
            tester,
            () => find.text(l.documentsTitle).evaluate().isNotEmpty,
          );
          await waitFor(
            tester,
            () => find.text('Fung Garments').evaluate().isEmpty,
          );
          expect(find.text('Mercury Drug'), findsOneWidget);
          expect(find.textContaining(l.docCount(1)), findsOneWidget);
          handle.dispose();
        },
      );
    });
  }

  testWidgets(
    'a lock while the view and an edit sheet are open: back to the unlock screen, nothing decrypted left, clipboard cleared',
    (tester) async {
      final log = ClipboardLog()..install();
      addTearDown(log.uninstall);
      await pumpApp(tester, 'en');
      await tester.tap(find.text("Fung's Garment"));
      await tester.pump();
      await waitFor(
        tester,
        () => find.text('Words found on it').evaluate().isNotEmpty,
      );
      await settleView(tester);
      await tapLabel(tester, 'Copy');
      expect(log.written, ['Line of page 1\n\nLine of page 2']);
      expect(ClipboardGuard.instance.pending, isTrue);
      // Edit details is open on top of the view.
      await tapLabel(tester, 'Edit details');
      await settleView(tester);
      await waitFor(
        tester,
        () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
      );
      expect(find.text('Edit details'), findsOneWidget);

      // Nobody touches the phone: the app locks.
      rig.h.now += 181000;
      await tester.pump(const Duration(seconds: 5));
      await settleView(tester);
      expect(find.text('Locked. Your documents are safe.'), findsOneWidget);
      expect(find.text('Edit details'), findsNothing);
      expect(find.text('Words found on it'), findsNothing);
      expect(find.textContaining('Fung'), findsNothing);
      expect(find.textContaining('Line of page'), findsNothing);
      expect(find.byType(Image), findsNothing);
      expect(log.written, [
        'Line of page 1\n\nLine of page 2',
        '',
      ], reason: 'the clipboard is emptied at the lock');
      expect(ClipboardGuard.instance.pending, isFalse);

      // The date suggestion was never accepted by the lock.
      await tester.runAsync(() async {
        await rig.h.session.unlock(testPassword);
        expect((await rig.docs.get('f1')).documentDateMs, isNull);
        rig.h.session.lock();
      });
    },
  );
  for (final cfg in [
    (
      lang: 'en',
      words: 'Words found on it',
      rotate: 'Rotate',
      wait: 'Please wait…',
      locked: 'Locked. Your documents are safe.',
    ),
    (
      lang: 'tl',
      words: 'Mga salitang nabasa rito',
      rotate: 'Paikutin',
      wait: 'Sandali lang…',
      locked: 'Naka-lock. Ligtas ang mga dokumento mo.',
    ),
  ]) {
    testWidgets(
      'a lock while a turn runs (${cfg.lang}): the unlock screen, and the page keeps its old turn with its old copy',
      (tester) async {
        await pumpApp(tester, cfg.lang);
        await tester.tap(find.text("Fung's Garment"));
        await tester.pump();
        await waitFor(
          tester,
          () => find.text(cfg.words).evaluate().isNotEmpty,
        );
        await settleView(tester);
        appQueue!.rotateGate = Completer<void>();
        await tapLabel(tester, cfg.rotate);
        await tester.pump();
        expect(find.text(cfg.wait), findsOneWidget);

        // Nobody touches the phone: the app locks while the turn waits.
        rig.h.now += 181000;
        await tester.pump(const Duration(seconds: 5));
        await settleView(tester);
        expect(find.text(cfg.locked), findsOneWidget);
        expect(find.text(cfg.wait), findsNothing);
        expect(find.byType(Image), findsNothing);
        // The queue drops the pending turn at the lock.
        appQueue!.rotateGate!.completeError(const QueueClosedException());
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);

        await tester.runAsync(() async {
          await rig.h.session.unlock(testPassword);
          final p = (await rig.docs.get('f1')).pages.first;
          expect(p.quarterTurns, 0);
          // The copy is still the one the page had before the turn.
          expect(
            sameBytes(
              await rig.vault.blobs.get(p.cleanedBlobId!),
              rig.pics['f1']![0].cleaned,
            ),
            isTrue,
          );
          rig.h.session.lock();
        });
      },
    );
  }
}

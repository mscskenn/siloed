// Task 18d-2 rulings 15 and 16: Rotate in the document view, and the Original
// photo shown turned. Real vault and AES-GCM blobs; the queue is DocQueue (its
// rotatePage writes the new copy and the new turn in one update, as the real
// one does; the real queue is tested in test/ai/processing_queue_test.dart).
import 'dart:async';

import 'package:dockeeper/ai/processing_queue.dart' show QueueClosedException;
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/document_view/page_viewer.dart';
import 'package:dockeeper/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../capture/capture_fakes.dart' show jpegOf;
import '../ui_helpers.dart';
import 'document_support.dart';

void main() {
  late DocRig rig;

  setUp(() => rig = DocRig());
  tearDown(() => rig.dispose());

  AppLocalizations l10n(String lang) => lookupAppLocalizations(Locale(lang));

  Future<KeeperDocument> stored(WidgetTester tester, String id) =>
      tester.runAsync(() => rig.docs.get(id)).then((v) => v!);

  Future<void> open(
    WidgetTester tester, {
    int pages = 2,
    String lang = 'en',
    double textScale = 1.0,
    Future<void> Function()? seed,
  }) async {
    await tester.runAsync(() async {
      await rig.unlock();
      await rig.addDoc('d1', pages: pages);
      await seed?.call();
    });
    await pumpDocument(tester, rig, 'd1', lang: lang, textScale: textScale);
    await waitForPicture(tester);
  }

  Finder rotateButton(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byType(TextButton),
  );

  bool enabled(WidgetTester tester, String label) =>
      tester.widget<TextButton>(rotateButton(label).first).onPressed != null;

  Finder boxTurns() =>
      find.descendant(of: find.byType(PageViewer), matching: find.byType(RotatedBox));

  Future<void> waitForNewCopy(WidgetTester tester, String id, String oldId) async {
    await waitFor(tester, () => rig.queue.rotated.isNotEmpty);
    await tester.runAsync(() async {
      for (var i = 0; i < 100; i++) {
        final p = (await rig.docs.get(id)).pages.first;
        if (p.cleanedBlobId != oldId) return;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
  }

  /// Waits until a turn that was started has ended (the button says Rotate
  /// again): reading the document again is real I/O.
  Future<void> turnEnded(WidgetTester tester) async {
    await tester.pump();
    await waitFor(tester, () => find.text('Rotate').evaluate().isNotEmpty);
    await settleView(tester);
  }

  group('the Rotate button', () {
    testWidgets('is the first page button of an image document, in both modes', (tester) async {
      await open(tester);
      expect(find.text('Rotate'), findsOneWidget);
      final wrap = tester.widget<Wrap>(
        find.ancestor(of: find.text('Rotate'), matching: find.byType(Wrap)).first,
      );
      final labels = [
        for (final c in wrap.children) find.descendant(of: find.byWidget(c), matching: find.byType(Text)),
      ];
      expect(tester.widget<Text>(labels[0]).data, 'Rotate');
      expect(tester.widget<Text>(labels[1]).data, 'Adjust corners');
      expect(tester.widget<Text>(labels[2]).data, 'Change pages');
      await tester.tap(find.text('Original photo'));
      await tester.pump();
      expect(find.text('Rotate'), findsOneWidget);
      final handle = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Rotate the page to the right'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('is not shown for another kind of file', (tester) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addFileDoc('f1', jpegOf(30, 40), 'application/zip');
      });
      await pumpDocument(tester, rig, 'f1');
      await settleView(tester);
      expect(find.text('Rotate'), findsNothing);
      expect(find.text('Adjust corners'), findsNothing);
    });

    testWidgets('a tap: Please wait, Adjust corners and Change pages off, the picture stays, then the new copy', (tester) async {
      await open(tester);
      final before = await stored(tester, 'd1');
      final oldCleaned = before.pages[0].cleanedBlobId!;
      final oldShown = shownPictures(tester).single;
      rig.queue.rotateGate = Completer<void>();

      await tapLabel(tester, 'Rotate');
      await tester.pump();
      expect(rig.queue.rotated, [('d1', before.pages[0].originalBlobId)]);
      expect(find.text('Please wait…'), findsOneWidget);
      expect(find.text('Rotate'), findsNothing);
      expect(enabled(tester, 'Please wait…'), isFalse);
      expect(enabled(tester, 'Adjust corners'), isFalse);
      expect(enabled(tester, 'Change pages'), isFalse);
      // No preview turn: the same picture, and nothing rotated in the box.
      expect(sameBytes(shownPictures(tester).single, oldShown), isTrue);
      expect(boxTurns(), findsNothing);
      // A second tap on the disabled button does nothing.
      await tester.tap(find.text('Please wait…'), warnIfMissed: false);
      await tester.pump();
      expect(rig.queue.rotated, hasLength(1));

      rig.queue.rotateGate!.complete();
      await waitForNewCopy(tester, 'd1', oldCleaned);
      await waitFor(tester, () => find.text('Rotate').evaluate().isNotEmpty);
      await settleView(tester);
      final after = await stored(tester, 'd1');
      expect(after.pages[0].quarterTurns, 1);
      expect(after.pages[0].cleanedBlobId, isNot(oldCleaned));
      expect(after.pages[1].quarterTurns, 0);
      expect(enabled(tester, 'Rotate'), isTrue);
      expect(enabled(tester, 'Adjust corners'), isTrue);
      expect(enabled(tester, 'Change pages'), isTrue);
      final newBytes = await tester.runAsync(
        () => rig.vault.blobs.get(after.pages[0].cleanedBlobId!),
      );
      await waitFor(tester, () => sameBytes(shownPictures(tester).single, newBytes!));
      expect(boxTurns(), findsNothing, reason: 'the cleaned copy already has the turn in its pixels');
    });

    testWidgets('turns the page that is shown, found by its original blob, and keeps the page', (tester) async {
      await open(tester);
      final before = await stored(tester, 'd1');
      await tester.drag(find.byType(PageView).first, const Offset(-400, 0));
      await settleView(tester);
      expect(find.text('Page 2 of 2'), findsOneWidget);
      await tapLabel(tester, 'Rotate');
      await turnEnded(tester);
      expect(rig.queue.rotated.single, ('d1', before.pages[1].originalBlobId));
      final after = await stored(tester, 'd1');
      expect(after.pages.map((p) => p.quarterTurns), [0, 1]);
      expect(find.text('Page 2 of 2'), findsOneWidget, reason: 'the page index is kept');
    });

    testWidgets('a cleanup failure shows the plain message; the turn stays', (tester) async {
      await open(tester);
      rig.queue.rotateRecordsError = 'StateError: boom';
      await tapLabel(tester, 'Rotate');
      await waitFor(tester, () => find.text(l10n('en').couldNotProcessPage).evaluate().isNotEmpty);
      await settleView(tester);
      final after = await stored(tester, 'd1');
      expect(after.pages[0].quarterTurns, 0);
      expect(find.text(l10n('en').couldNotProcessPage), findsWidgets);
      expect(enabled(tester, 'Rotate'), isTrue);
    });

    testWidgets('QueueClosedException says nothing; another error says something went wrong', (tester) async {
      await open(tester);
      rig.queue.rotateError = const QueueClosedException();
      await tapLabel(tester, 'Rotate');
      await turnEnded(tester);
      expect(find.text(l10n('en').somethingWrong), findsNothing);
      expect(find.text(l10n('en').couldNotProcessPage), findsNothing);
      expect(enabled(tester, 'Rotate'), isTrue);

      rig.queue.rotateError = StateError('disk');
      await tapLabel(tester, 'Rotate');
      await turnEnded(tester);
      expect(find.text(l10n('en').documentGone), findsNothing, reason: 'the document is still there');

      rig.queue.rotateError = Exception('disk');
      await tapLabel(tester, 'Rotate');
      await waitFor(tester, () => find.text(l10n('en').somethingWrong).evaluate().isNotEmpty);
    });

    testWidgets('a page that is gone (ArgumentError) just reloads', (tester) async {
      await open(tester);
      rig.queue.rotateError = ArgumentError('no such page');
      await tapLabel(tester, 'Rotate');
      await turnEnded(tester);
      expect(tester.takeException(), isNull);
      expect(enabled(tester, 'Rotate'), isTrue);
    });

    testWidgets('a lock while it runs: nothing is shown or written afterwards, no error', (tester) async {
      await open(tester);
      final before = await stored(tester, 'd1');
      rig.queue.rotateGate = Completer<void>();
      await tapLabel(tester, 'Rotate');
      await tester.pump();
      expect(find.text('Please wait…'), findsOneWidget);
      rig.h.session.lock();
      await tester.pump();
      // The real queue's close() either waits for a running turn (both land) or
      // drops a pending one with QueueClosedException (nothing changes); here
      // the turn is dropped.
      rig.queue.rotateGate!.completeError(const QueueClosedException());
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      expect(find.byType(Image), findsNothing, reason: 'nothing decrypted stays on the screen');
      await tester.runAsync(() async {
        await rig.h.session.unlock(testPassword);
        final p = (await rig.docs.get('d1')).pages[0];
        // The turn and the copy go together: both old (the key was gone).
        expect(p.quarterTurns, 0);
        expect(p.cleanedBlobId, before.pages[0].cleanedBlobId);
        rig.h.session.lock();
      });
    });
  });

  group('the Original photo is shown turned (display only)', () {
    Future<void> turnPage(WidgetTester tester, int q) async {
      await tester.runAsync(
        () => rig.docs.update('d1', (d) => d.pages[0].quarterTurns = q),
      );
    }

    testWidgets('a page with one turn: the original is in a RotatedBox(1) in the box; the cleaned copy is not', (tester) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc('d1', pages: 1);
        await rig.docs.update('d1', (d) => d.pages[0].quarterTurns = 1);
      });
      await pumpDocument(tester, rig, 'd1');
      await waitForPicture(tester);
      expect(boxTurns(), findsNothing, reason: 'cleaned copy: the turn is in its pixels');

      await tester.tap(find.text('Original photo'));
      await tester.pump();
      await waitFor(tester, () => boxTurns().evaluate().isNotEmpty);
      expect(tester.widget<RotatedBox>(boxTurns()).quarterTurns, 1);
      // For an odd turn the decode is limited by HEIGHT (it becomes the width).
      final image = tester.widget<Image>(
        find.descendant(of: boxTurns(), matching: find.byType(Image)),
      );
      final provider = image.image as ResizeImage;
      expect(provider.width, isNull);
      expect(provider.height, isNotNull);

      await tester.tap(find.text('Cleaned copy'));
      await tester.pump();
      await waitFor(tester, () => boxTurns().evaluate().isEmpty);
    });

    testWidgets('switching Cleaned -> Original on a rotated page never turns the old cleaned copy while loading', (tester) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc('d1', pages: 1);
        await rig.docs.update('d1', (d) => d.pages[0].quarterTurns = 2);
      });
      await pumpDocument(tester, rig, 'd1');
      await waitForPicture(tester);
      final cleanedShown = shownPictures(tester).single;
      expect(boxTurns(), findsNothing);

      // Tap Original photo: before the async originalPreview finishes, the
      // viewer still holds the cleaned bytes and must NOT rotate them.
      await tester.tap(find.text('Original photo'));
      await tester.pump();
      if (shownPictures(tester).isNotEmpty &&
          sameBytes(shownPictures(tester).single, cleanedShown)) {
        expect(
          boxTurns(),
          findsNothing,
          reason: 'cleaned copy bytes already have the turn baked in',
        );
      }

      // Once originalPreview resolves, it renders inside RotatedBox(2).
      await waitFor(tester, () => boxTurns().evaluate().isNotEmpty);
      expect(tester.widget<RotatedBox>(boxTurns()).quarterTurns, 2);
      expect(sameBytes(shownPictures(tester).single, cleanedShown), isFalse);
    });

    for (final q in [0, 2, 3]) {
      testWidgets('turn $q is drawn with that many quarter turns', (tester) async {
        await tester.runAsync(() async {
          await rig.unlock();
          await rig.addDoc('d1', pages: 1);
        });
        await turnPage(tester, q);
        await pumpDocument(tester, rig, 'd1');
        await tester.tap(find.text('Original photo'));
        await tester.pump();
        if (q == 0) {
          await waitFor(tester, () => shownPictures(tester).isNotEmpty);
          expect(boxTurns(), findsNothing);
        } else {
          await waitFor(tester, () => boxTurns().evaluate().isNotEmpty);
          expect(tester.widget<RotatedBox>(boxTurns()).quarterTurns, q);
        }
      });
    }

    testWidgets('the full-screen view turns the original too, and the stored bytes are never touched', (tester) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc('d1', pages: 1);
        await rig.docs.update('d1', (d) => d.pages[0].quarterTurns = 1);
      });
      final original = await tester.runAsync(
        () async => rig.vault.blobs.get((await rig.docs.get('d1')).pages[0].originalBlobId),
      );
      await pumpDocument(tester, rig, 'd1');
      await tester.tap(find.text('Original photo'));
      await tester.pump();
      await waitFor(tester, () => boxTurns().evaluate().isNotEmpty);
      await tester.tap(find.byType(PageView).first);
      await settleView(tester);
      expect(find.text('Close'), findsOneWidget);
      await waitFor(tester, () => find.byType(RotatedBox).evaluate().isNotEmpty);
      final inFull = find.descendant(of: find.byType(FullScreenPages), matching: find.byType(RotatedBox));
      expect(tester.widget<RotatedBox>(inFull).quarterTurns, 1);
      final now = await tester.runAsync(
        () async => rig.vault.blobs.get((await rig.docs.get('d1')).pages[0].originalBlobId),
      );
      expect(now, original);
    });
  });

  group('layout', () {
    for (final lang in ['en', 'tl']) {
      testWidgets('page buttons at 360 dp and 1.3x in $lang wrap without overflow, also while waiting', (tester) async {
        await open(tester, lang: lang, textScale: 1.3);
        expect(tester.takeException(), isNull);
        expectLabelledAndBigEnough(tester);
        expect(find.text(l10n(lang).rotate), findsOneWidget);
        rig.queue.rotateGate = Completer<void>();
        await tapLabel(tester, l10n(lang).rotate);
        await tester.pump();
        expect(find.text(l10n(lang).pleaseWait), findsOneWidget);
        expect(tester.takeException(), isNull);
        expectLabelledAndBigEnough(tester);
        rig.queue.rotateGate!.complete();
        await settleView(tester);
      });
    }
  });
}

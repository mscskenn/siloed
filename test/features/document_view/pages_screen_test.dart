// Task 18c rulings 29-31 and 36: the Pages screen (reorder, remove). Real
// vault, real documents, real blobs, real AES-GCM.
import 'package:dockeeper/ai/processing_queue.dart' show QueueStatus;
import 'package:dockeeper/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_helpers.dart';
import 'document_support.dart';

void main() {
  late DocRig rig;

  setUp(() => rig = DocRig());
  tearDown(() => rig.dispose());

  Future<KeeperDocument> stored(WidgetTester tester, String id) =>
      tester.runAsync(() => rig.docs.get(id)).then((v) => v!);

  Future<List<String>> order(WidgetTester tester, String id) async => [
    for (final p in (await stored(tester, id)).pages) p.originalBlobId,
  ];

  Future<Set<String>> blobIds(WidgetTester tester) => tester
      .runAsync(() async => (await rig.vault.blobs.listIds()).toSet())
      .then((v) => v!);

  Finder card(int i) => find.byKey(ValueKey('page-card-$i'));
  Finder inCard(int i, String label) =>
      find.descendant(of: card(i), matching: find.text(label));

  Future<void> open(WidgetTester tester, int pages, {String id = 'd1'}) async {
    await tester.runAsync(() async {
      await rig.unlock();
      await rig.addDoc(id, pages: pages);
    });
    await pumpPages(tester, rig, id);
    // Wait for the pictures too: on Windows a blob that is still being read
    // cannot be deleted.
    await waitFor(tester, () => find.byType(Image).evaluate().length == pages);
  }

  /// Lets the real writes of a tap finish, then the screen redraw.
  Future<void> settleWork(WidgetTester tester) async {
    await settleIo(tester);
    await tester.pumpAndSettle();
  }

  /// Waits (real time) until the screen is no longer busy with a change: the
  /// Add page button is on again. The saved record is read only after that, so
  /// the test never reads the file while it is being replaced (Windows refuses).
  Future<void> waitIdle(WidgetTester tester) async {
    bool idle() {
      final b = find.widgetWithText(OutlinedButton, 'Add page');
      return b.evaluate().isNotEmpty &&
          tester.widget<OutlinedButton>(b).onPressed != null;
    }

    await tester.pump();
    for (var i = 0; i < 400 && !idle(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(idle(), isTrue, reason: 'the change did not finish');
    await settleWork(tester);
  }

  /// After a tap: waits until the change is done, then checks the saved order.
  Future<void> waitOrder(WidgetTester tester, List<String> expected) async {
    await waitIdle(tester);
    expect(await order(tester, 'd1'), expected);
  }

  Future<void> tapCard(WidgetTester tester, int i, String label) async {
    await tester.ensureVisible(inCard(i, label));
    await tester.pump();
    await tester.tap(inCard(i, label));
    await tester.pump();
  }

  /// Taps the dialog's "Remove page" and waits until the change is done.
  Future<void> confirmRemove(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Remove page'),
      ),
    );
    await waitIdle(tester);
  }

  group('what is shown', () {
    testWidgets(
      'one card per page in order; the buttons that make no sense are hidden',
      (tester) async {
        await open(tester, 3);
        expect(find.text('Pages'), findsOneWidget);
        for (var i = 0; i < 3; i++) {
          expect(inCard(i, 'Page ${i + 1}'), findsOneWidget);
        }
        expect(inCard(0, 'Move up'), findsNothing, reason: 'first page');
        expect(inCard(0, 'Move down'), findsOneWidget);
        expect(inCard(1, 'Move up'), findsOneWidget);
        expect(inCard(1, 'Move down'), findsOneWidget);
        expect(inCard(2, 'Move up'), findsOneWidget);
        expect(inCard(2, 'Move down'), findsNothing, reason: 'last page');
        for (var i = 0; i < 3; i++) {
          expect(inCard(i, 'Remove page'), findsOneWidget);
        }
        expect(find.text('Add page'), findsOneWidget);
        // The thumbnail of each page is shown (decrypted in memory).
        await waitFor(tester, () => find.byType(Image).evaluate().length == 3);
      },
    );

    testWidgets('a one-page document has no Remove page button', (
      tester,
    ) async {
      await open(tester, 1);
      expect(inCard(0, 'Remove page'), findsNothing);
      expect(inCard(0, 'Move up'), findsNothing);
      expect(inCard(0, 'Move down'), findsNothing);
      expect(find.text('Add page'), findsOneWidget);
    });

    testWidgets('a page without a thumbnail yet shows a tile, not a crash', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc('d1', pages: 2, processed: false);
      });
      await pumpPages(tester, rig, 'd1');
      expect(find.byType(Image), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('reorder (ruling 30)', () {
    testWidgets('Move down and Move up are saved at once', (tester) async {
      await open(tester, 3);
      final a = await order(tester, 'd1');
      await tapCard(tester, 0, 'Move down');
      await waitOrder(tester, [a[1], a[0], a[2]]);
      await tapCard(tester, 2, 'Move up');
      await waitOrder(tester, [a[1], a[2], a[0]]);
    });

    testWidgets('the cards follow the saved order', (tester) async {
      await open(tester, 2);
      final pics = rig.pics['d1']!;
      bool firstCardShows(int page) {
        final images = tester.widgetList<Image>(find.byType(Image)).toList();
        return images.length == 2 &&
            sameBytes(bytesOf(images[0].image)!, pics[page].thumb);
      }

      await waitFor(tester, () => firstCardShows(0));
      await tapCard(tester, 0, 'Move down');
      await settleWork(tester);
      await waitFor(tester, () => firstCardShows(1));
    });

    testWidgets(
      'a stale screen does nothing: the page is not where this screen thinks it is',
      (tester) async {
        await open(tester, 3);
        final a = await order(tester, 'd1');
        // Somebody else reordered the pages after this screen loaded them:
        // [A, B, C] became [B, A, C].
        await tester.runAsync(
          () => rig.docs.update('d1', (d) {
            final p = d.pages.removeAt(0);
            d.pages.insert(1, p);
          }),
        );
        expect(await order(tester, 'd1'), [a[1], a[0], a[2]]);
        // The screen still shows [A, B, C]. "Move down" on its first card says
        // "page A is at position 0" - but position 0 is B now, so (ruling 30)
        // nothing moves. Moving A from where it is now would give [B, C, A].
        await tapCard(tester, 0, 'Move down');
        await waitOrder(tester, [a[1], a[0], a[2]]);
      },
    );

    testWidgets('a move that cannot happen changes nothing', (tester) async {
      await open(tester, 2);
      final a = await order(tester, 'd1');
      // The other page was removed meanwhile: A is alone, so it cannot move.
      await tester.runAsync(() => rig.docs.removePage('d1', a[1]));
      await tapCard(tester, 0, 'Move down');
      await settleWork(tester);
      expect(await order(tester, 'd1'), [a[0]]);
      expect(tester.takeException(), isNull);
    });
  });

  group('remove (ruling 31)', () {
    testWidgets('it asks first; Cancel keeps the page', (tester) async {
      await open(tester, 3);
      final before = await order(tester, 'd1');
      final blobsBefore = await blobIds(tester);
      await tapCard(tester, 1, 'Remove page');
      await tester.pumpAndSettle();
      expect(find.text('Remove page 2?'), findsOneWidget);
      expect(
        find.text(
          "Its photo and cleaned copy are deleted from the app. This can't be undone.",
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Remove page 2?'), findsNothing);
      expect(await order(tester, 'd1'), before);
      expect(await blobIds(tester), blobsBefore);
    });

    testWidgets('the barrier does not remove it either', (tester) async {
      await open(tester, 2);
      await tapCard(tester, 0, 'Remove page');
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(await order(tester, 'd1'), hasLength(2));
    });

    testWidgets('confirming deletes exactly that page and its three blobs', (
      tester,
    ) async {
      await open(tester, 3);
      final doc = await stored(tester, 'd1');
      final gone = doc.pages[1];
      final mine = {
        gone.originalBlobId,
        gone.cleanedBlobId!,
        gone.thumbBlobId!,
      };
      final blobsBefore = await blobIds(tester);
      expect(blobsBefore, containsAll(mine));
      await tapCard(tester, 1, 'Remove page');
      await confirmRemove(tester);
      final after = await stored(tester, 'd1');
      expect(after.pages.map((p) => p.originalBlobId), [
        doc.pages[0].originalBlobId,
        doc.pages[2].originalBlobId,
      ]);
      final blobsAfter = await blobIds(tester);
      expect(
        blobsBefore.difference(blobsAfter),
        mine,
        reason: 'only that page lost its blobs',
      );
      expect(blobsAfter.difference(blobsBefore), isEmpty);
      // The screen shows two pages, numbered again.
      await waitFor(tester, () => card(2).evaluate().isEmpty);
      await tester.pumpAndSettle();
      expect(find.text('Page 1'), findsOneWidget);
      expect(find.text('Page 2'), findsOneWidget);
      expect(find.text('Page 3'), findsNothing);
    });

    testWidgets(
      'if the page became the last one anyway: Something went wrong, nothing removed',
      (tester) async {
        await open(tester, 2);
        final a = await order(tester, 'd1');
        // The other page is removed elsewhere: Remove page on A would now
        // remove the only page.
        await tester.runAsync(() => rig.docs.removePage('d1', a[1]));
        await tapCard(tester, 0, 'Remove page');
        await confirmRemove(tester);
        await waitFor(
          tester,
          () => find
              .text('Something went wrong. Please try again.')
              .evaluate()
              .isNotEmpty,
        );
        expect(
          find.text('Something went wrong. Please try again.'),
          findsOneWidget,
        );
        expect(await order(tester, 'd1'), [a[0]]);
      },
    );
  });

  testWidgets('the document is gone: says so', (tester) async {
    await open(tester, 2);
    await tester.runAsync(() => rig.docs.moveToTrash('d1'));
    await tapCard(tester, 0, 'Move down');
    await waitFor(
      tester,
      () =>
          find.text('This document is no longer there.').evaluate().isNotEmpty,
    );
    expect(find.text('This document is no longer there.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the screen ends cleanly (no timers, no subscriptions left)', (
    tester,
  ) async {
    await open(tester, 2);
    rig.queue.emit(const QueueStatus(0, 'd1'));
    rig.queue.emit(const QueueStatus(0, null));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
}

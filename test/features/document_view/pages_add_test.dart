// Task 18c rule 32 and 36: adding pages from the Pages screen, with the fake
// camera and the fake picker. Real vault, real blobs, real appendPages.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/capture/camera_port.dart';
import 'package:dockeeper/features/import/picker_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../capture/capture_fakes.dart';
import '../ui_helpers.dart';
import 'document_support.dart';

Uint8List _pdf() => Uint8List.fromList([
  ...ascii.encode('%PDF-1.7\n'),
  ...List<int>.generate(3000, (i) => i & 0xFF),
]);

void main() {
  late DocRig rig;
  late FakeCamera camera;

  setUp(() {
    rig = DocRig();
    camera = FakeCamera([]);
  });
  tearDown(() => rig.dispose());

  CameraPortFactory factory() =>
      (_) => camera;

  Future<KeeperDocument> stored(WidgetTester tester) =>
      tester.runAsync(() => rig.docs.get('d1')).then((v) => v!);

  Future<List<Uint8List>> originals(WidgetTester tester, KeeperDocument d) =>
      tester
          .runAsync(
            () async => [
              for (final p in d.pages)
                await rig.vault.blobs.get(p.originalBlobId),
            ],
          )
          .then((v) => v!);

  Future<void> open(
    WidgetTester tester, {
    int pages = 2,
    bool process = false,
  }) async {
    await tester.runAsync(() async {
      await rig.unlock();
      await rig.addDoc('d1', pages: pages);
    });
    rig.queue.processOnEnqueue = process;
    await pumpPages(tester, rig, 'd1', camera: factory());
    await waitFor(tester, () => find.byType(Image).evaluate().length == pages);
  }

  Future<void> openAddSheet(WidgetTester tester) async {
    await tester.tap(find.text('Add page'));
    await tester.pumpAndSettle();
    // The sheet is titled "Add page" (not "Add document").
    expect(find.text('Add page'), findsNWidgets(2));
    expect(find.text('Add document'), findsNothing);
  }

  group('from the camera', () {
    testWidgets(
      'a photo is appended after the existing pages, with its corners, and gets processed',
      (tester) async {
        final shot = jpegOf(120, 160, seed: 77);
        camera.shots.add(shot);
        await open(tester, process: true);
        final before = await stored(tester);
        await openAddSheet(tester);
        await tester.tap(find.text('Take a photo'));
        await waitFor(
          tester,
          () =>
              find.byKey(const ValueKey('fake-preview')).evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        // The new photos are numbered from 1 in the capture screens.
        expect(find.text('Page 1'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Take a photo'));
        await tester.pump();
        await waitFor(
          tester,
          () =>
              find.text('Check the corners').evaluate().isNotEmpty ||
              find.text('Find the corners').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        await tapLabel(tester, 'Save document');
        // Back on the Pages screen, with three pages.
        await waitFor(
          tester,
          () => find.byKey(const ValueKey('page-card-2')).evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        expect(find.text('Pages'), findsOneWidget);

        final after = await stored(tester);
        expect(after.pages, hasLength(3));
        expect(after.pages.take(2).map((p) => p.originalBlobId), [
          before.pages[0].originalBlobId,
          before.pages[1].originalBlobId,
        ]);
        expect((await originals(tester, after)).last, shot);
        final corners = after.pages.last.corners!;
        final expected = [
          10 / 120,
          10 / 160,
          110 / 120,
          12 / 160,
          108 / 120,
          150 / 160,
          12 / 120,
          148 / 160,
        ];
        for (var i = 0; i < 8; i++) {
          expect(corners[i], closeTo(expected[i], 1e-9));
        }
        expect(after.pages.last.needsCornerCheck, isFalse);
        expect(rig.queue.enqueued, ['d1']);
        expect(rig.detector.disposed, 1);
        expect(camera.disposed, camera.opened);
        // The queue finishes the new page; the screen picks it up.
        await waitFor(tester, () => find.byType(Image).evaluate().length == 3);
        final done = await stored(tester);
        expect(done.pages.last.thumbBlobId, isNotNull);
        expect(done.pages.last.cleanedBlobId, isNotNull);
      },
    );

    testWidgets('Cancel on the camera adds nothing', (tester) async {
      await open(tester);
      await openAddSheet(tester);
      await tester.tap(find.text('Take a photo'));
      await waitFor(
        tester,
        () => find.byKey(const ValueKey('fake-preview')).evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Pages'), findsOneWidget);
      expect((await stored(tester)).pages, hasLength(2));
      expect(rig.queue.enqueued, isEmpty);
    });

    testWidgets(
      'the document was trashed meanwhile: "no longer there", nothing added',
      (tester) async {
        camera.shots.add(jpegOf(120, 160, seed: 5));
        await open(tester);
        await openAddSheet(tester);
        await tester.tap(find.text('Take a photo'));
        await waitFor(
          tester,
          () =>
              find.byKey(const ValueKey('fake-preview')).evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Take a photo'));
        await tester.pump();
        await waitFor(
          tester,
          () =>
              find.text('Check the corners').evaluate().isNotEmpty ||
              find.text('Find the corners').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        await tester.runAsync(() => rig.docs.moveToTrash('d1'));
        await tapLabel(tester, 'Save document');
        await waitFor(
          tester,
          () => find
              .text('This document is no longer there.')
              .evaluate()
              .isNotEmpty,
        );
        expect((await stored(tester)).pages, hasLength(2));
        expect(rig.queue.enqueued, isEmpty);
        // The photo is still on the screen: it can be thrown away.
        expect(find.text('Save document'), findsOneWidget);
      },
    );
  });

  group('from the phone', () {
    testWidgets(
      'photos are appended in picked order; the copies are gone; the new pages get processed',
      (tester) async {
        final a = jpegOf(120, 160, seed: 11), b = jpegOf(120, 160, seed: 12);
        await open(tester, process: true);
        final before = await stored(tester);
        rig.picker.next = [('one.jpg', a), ('two.jpg', b)];
        await openAddSheet(tester);
        await tester.tap(find.text('Choose from phone'));
        await waitFor(
          tester,
          () => find.text('2 pages were added.').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        // No "one document or separate" question; the gallery reminder shows.
        expect(find.text('Saved'), findsOneWidget);
        expect(
          find.textContaining('copies in your phone gallery'),
          findsOneWidget,
        );
        expect(countPickerCacheFiles(rig.h.cache), 0);
        expect(rig.picker.cleared, greaterThan(0));
        await tester.tap(find.text('Done'));
        await waitFor(
          tester,
          () => find.byKey(const ValueKey('page-card-3')).evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        final after = await stored(tester);
        expect(after.pages, hasLength(4));
        expect(after.pages.take(2).map((p) => p.originalBlobId), [
          before.pages[0].originalBlobId,
          before.pages[1].originalBlobId,
        ]);
        final all = await originals(tester, after);
        expect(all[2], a);
        expect(all[3], b);
        expect(rig.queue.enqueued, ['d1']);
        await waitFor(tester, () => find.byType(Image).evaluate().length == 4);
      },
    );

    testWidgets(
      'a PDF in the pick: nothing is added, copies deleted, a clear message',
      (tester) async {
        await open(tester);
        rig.picker.next = [
          ('one.jpg', jpegOf(120, 160, seed: 11)),
          ('two.pdf', _pdf()),
        ];
        await openAddSheet(tester);
        await tester.tap(find.text('Choose from phone'));
        await waitFor(
          tester,
          () => find
              .text('Only photos can be added as pages. Nothing was added.')
              .evaluate()
              .isNotEmpty,
        );
        await tester.pumpAndSettle();
        expect(countPickerCacheFiles(rig.h.cache), 0);
        expect(
          find.textContaining('copies in your phone gallery'),
          findsNothing,
        );
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect((await stored(tester)).pages, hasLength(2));
        expect(rig.queue.enqueued, isEmpty);
      },
    );

    testWidgets('the document is gone: "no longer there", copies deleted', (
      tester,
    ) async {
      await open(tester);
      await tester.runAsync(() => rig.docs.moveToTrash('d1'));
      rig.picker.next = [('one.jpg', jpegOf(120, 160, seed: 11))];
      await openAddSheet(tester);
      await tester.tap(find.text('Choose from phone'));
      await waitFor(
        tester,
        () => find
            .text('This document is no longer there.')
            .evaluate()
            .isNotEmpty,
      );
      expect(countPickerCacheFiles(rig.h.cache), 0);
      expect(rig.queue.enqueued, isEmpty);
    });

    testWidgets('cancelling the picker comes back to the Pages screen', (
      tester,
    ) async {
      await open(tester);
      rig.picker.next = null;
      await openAddSheet(tester);
      await tester.tap(find.text('Choose from phone'));
      await waitFor(tester, () => find.text('Pages').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      expect((await stored(tester)).pages, hasLength(2));
    });
  });
}

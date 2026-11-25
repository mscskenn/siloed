// Task 16 widget tests through the production startup path (DocKeeperApp):
// unlock, Add document, Take a photo with a fake camera, Check corners, Add
// page, Save document, in English and in Tagalog, plus the edge cases.
import 'dart:async';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/ai/cleanup_engine.dart';
import 'package:dockeeper/ai/edge_detector.dart';
import 'package:dockeeper/app.dart';
import 'package:dockeeper/core/vault/vault.dart';
import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/capture/camera_port.dart';
import 'package:dockeeper/features/capture/capture_flow.dart';
import 'package:dockeeper/features/capture/capture_review.dart';
import 'package:dockeeper/features/capture/corner_handles.dart';
import 'package:dockeeper/l10n/app_delegates.dart';
import 'package:dockeeper/features/capture/open_settings.dart';
import 'package:dockeeper/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../import/import_fakes.dart';
import '../ui_helpers.dart';
import 'capture_fakes.dart';

void main() {
  late Harness h;
  late SecretKey dataKey;
  late FakeCamera camera;
  late FakeEdgeDetector detector;
  late List<RecordingQueue> queues;
  late List<MethodCall> deviceCalls;

  setUp(() {
    h = Harness();
    camera = FakeCamera([]);
    detector = FakeEdgeDetector();
    queues = [];
    deviceCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(deviceChannelName), (
          call,
        ) async {
          deviceCalls.add(call);
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(deviceChannelName), null);
    h.dispose();
  });

  AppLocalizations l10n(String lang) => lookupAppLocalizations(Locale(lang));

  Future<void> pumpApp(WidgetTester tester, {String lang = 'en'}) async {
    setWindow(tester);
    final l = l10n(lang);
    await tester.runAsync(() async => dataKey = (await h.seed()).dataKey);
    await tester.pumpWidget(
      DocKeeperApp(
        key: UniqueKey(),
        rootDir: h.root,
        cacheDir: h.cache,
        nowMs: () => h.now,
        kdf: fastKdf,
        runKdf: immediateRunner,
        locale: Locale(lang),
        biometric: h.biometric,
        filePicker: FakePicker(h.cache),
        queueFactory: (v, d) {
          final q = RecordingQueue(v, d);
          queues.add(q);
          return q;
        },
        edgeDetectorFactory: () => detector,
        cameraFactory: (_) => camera,
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    await typeInto(tester, l.masterPassword, testPassword);
    await tapLabel(tester, l.unlock);
    await waitFor(tester, () => find.text(l.documentsTitle).evaluate().isNotEmpty);
    await tester.pumpAndSettle();
  }

  /// Add document -> Take a photo; waits for the viewfinder.
  Future<void> openCamera(WidgetTester tester, String lang) async {
    final l = l10n(lang);
    await tapLabel(tester, l.addDocument);
    await tester.pumpAndSettle();
    await tapLabel(tester, l.takePhoto);
    await waitFor(
      tester,
      () => find.byKey(const ValueKey('fake-preview')).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
  }

  /// Taps the shutter and waits until the Check corners screen shows.
  Future<void> shoot(WidgetTester tester, String lang) async {
    final l = l10n(lang);
    await tester.tap(find.widgetWithText(FilledButton, l.takePhoto));
    await tester.pump();
    await waitFor(
      tester,
      () =>
          find.text(l.checkCorners).evaluate().isNotEmpty ||
          find.text(l.findCorners).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
  }

  Finder handle(int i) => find.byKey(ValueKey('corner-handle-$i'));

  Future<List<KeeperDocument>> storedDocs(WidgetTester tester) => tester.runAsync(() async {
    final vault = Vault.open(h.root, dataKey, deviceId: 'check');
    return DocumentRepository(vault).loadAll();
  }).then((v) => v!);

  Future<List<Uint8List>> originalsOf(WidgetTester tester, KeeperDocument d) => tester.runAsync(() async {
    final vault = Vault.open(h.root, dataKey, deviceId: 'check');
    return [for (final p in d.pages) await vault.blobs.get(p.originalBlobId)];
  }).then((v) => v!);

  Future<int> blobCount(WidgetTester tester) => tester.runAsync(() async {
    final vault = Vault.open(h.root, dataKey, deviceId: 'check');
    return (await vault.blobs.listIds()).length;
  }).then((v) => v!);

  for (final lang in ['en', 'tl']) {
    group('capture flow in $lang', () {
      testWidgets('two photos become one document with two pages', (tester) async {
        final l = l10n(lang);
        final a = jpegOf(120, 160, seed: 1), b = jpegOf(120, 160, seed: 2);
        camera.shots.addAll([a, b]);
        await pumpApp(tester, lang: lang);
        await openCamera(tester, lang);
        expect(find.text(l.pageN(1)), findsOneWidget);

        await shoot(tester, lang);
        expect(find.text(l.checkCorners), findsOneWidget);
        expect(find.text(l.checkCornersBody), findsOneWidget);
        expect(find.text(l.pageXofY(1, 1)), findsOneWidget);

        await tapLabel(tester, l.addPage);
        await waitFor(
          tester,
          () => find.byKey(const ValueKey('fake-preview')).evaluate().isNotEmpty,
        );
        expect(find.text(l.pageN(2)), findsOneWidget, reason: 'the camera says which page');
        await shoot(tester, lang);
        expect(find.text(l.pageXofY(2, 2)), findsOneWidget);
        expect(find.text(l.pageN(1)), findsOneWidget);
        expect(find.text(l.pageN(2)), findsOneWidget);
        expect(await blobCount(tester), 0, reason: 'nothing is written before Save');

        await tapLabel(tester, l.saveDocument);
        await waitFor(tester, () => find.text(l.skipForNow).evaluate().isNotEmpty);
        await tapLabel(tester, l.skipForNow);
        await waitFor(tester, () => find.text(l.wordsFound).evaluate().isNotEmpty);
        await settleIo(tester);
        // The view of the NEW document is open (it has no name yet); Back goes
        // to the library, which lists it.
        expect(find.text(l.unnamedSource), findsWidgets);
        expect(find.text(l.pageXofY(1, 2)).evaluate().isEmpty, isTrue);
        expect(find.text(l.swipeNext(1, 2)), findsOneWidget);
        await tester.tap(find.text(l.back));
        await waitFor(tester, () => find.text(l.documentsTitle).evaluate().isNotEmpty);
        await tester.pumpAndSettle();
        await settleIo(tester);

        final docs = await storedDocs(tester);
        expect(docs, hasLength(1));
        final d = docs.single;
        expect(d.pages, hasLength(2));
        // The originals are the camera's bytes, in order.
        expect(await originalsOf(tester, d), [a, b]);
        for (final p in d.pages) {
          expect(p.originalMime, 'image/jpeg');
          expect(p.needsCornerCheck, isFalse);
          final c = p.corners!;
          final expected = [10 / 120, 10 / 160, 110 / 120, 12 / 160, 108 / 120, 150 / 160, 12 / 120, 148 / 160];
          for (var i = 0; i < 8; i++) {
            expect(c[i], closeTo(expected[i], 1e-9), reason: 'corner value $i');
          }
        }
        expect(queues.last.enqueued, [d.id], reason: 'enqueued exactly once');
        expect(detector.calls, 2);
        expect(detector.disposed, 1, reason: 'one detector per flow, disposed at the end');
        expect(camera.disposed, camera.opened);
        expect(countCaptureTempFiles(h.cache), 0);
      });
    });
  }

  group('the viewfinder', () {
    testWidgets('the shutter is disabled while a shot is being taken', (tester) async {
      camera.shots.add(jpegOf(120, 160));
      camera.shotGate = Completer<void>();
      await pumpApp(tester);
      await openCamera(tester, 'en');
      final shutter = find.widgetWithText(FilledButton, 'Take a photo');
      await tester.tap(shutter);
      await tester.pump();
      expect(tester.widget<FilledButton>(shutter).onPressed, isNull);
      await tester.tap(shutter, warnIfMissed: false);
      await tester.pump();
      expect(camera.taken, 1);
      camera.shotGate!.complete();
      await waitFor(tester, () => find.text('Check the corners').evaluate().isNotEmpty);
    });

    testWidgets('Cancel with no photo returns to the documents', (tester) async {
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Documents'), findsOneWidget);
      expect(camera.disposed, camera.opened);
      expect(await storedDocs(tester), isEmpty);
    });

    testWidgets('no auto-lock while it is open; the timer restarts afterwards', (tester) async {
      camera.shots.add(jpegOf(120, 160));
      await pumpApp(tester);
      await openCamera(tester, 'en');
      h.now += 200 * 1000;
      await tester.pump(const Duration(seconds: 6));
      expect(find.byKey(const ValueKey('fake-preview')), findsOneWidget);
      await shoot(tester, 'en');
      expect(find.text('Check the corners'), findsOneWidget);
      // Normal in-app use again: a long idle time locks.
      h.now += 181 * 1000;
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.text('Locked. Your documents are safe.'), findsOneWidget);
    });

    testWidgets('permission denied: explanation, Open settings, retry on resume', (tester) async {
      camera.openError = const CameraProblem(CameraProblemKind.permissionDenied, 'CameraAccessDenied');
      camera.shots.add(jpegOf(120, 160));
      await pumpApp(tester);
      await tapLabel(tester, 'Add document');
      await tester.pumpAndSettle();
      await tapLabel(tester, 'Take a photo');
      await waitFor(tester, () => find.text('The camera is not allowed').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      expect(find.text(l10n('en').cameraNotAllowedBody), findsOneWidget);
      expect(find.text('Open settings'), findsOneWidget);
      expect(find.text('Cancel'), findsWidgets);

      await tester.tap(find.text('Open settings'));
      await tester.pump();
      expect(deviceCalls.map((c) => c.method), ['openAppSettings']);

      // The person allows the camera in the settings and comes back.
      camera.openError = null;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(); // the hold is given back now, before time moves
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await waitFor(
        tester,
        () => find.byKey(const ValueKey('fake-preview')).evaluate().isNotEmpty,
      );
      expect(find.text('The camera is not allowed'), findsNothing);
    });

    testWidgets('permission denied in Tagalog shows the Tagalog explanation', (tester) async {
      camera.openError = const CameraProblem(CameraProblemKind.permissionDenied);
      await pumpApp(tester, lang: 'tl');
      await tapLabel(tester, l10n('tl').addDocument);
      await tester.pumpAndSettle();
      await tapLabel(tester, l10n('tl').takePhoto);
      await waitFor(
        tester,
        () => find.text(l10n('tl').openSettings).evaluate().isNotEmpty,
      );
      expect(find.text(l10n('tl').cameraNotAllowedBody), findsOneWidget);
    });

    testWidgets('another camera error: plain words and Cancel, no settings button', (tester) async {
      camera.openError = const CameraProblem(CameraProblemKind.failed, 'cameraNotFound');
      await pumpApp(tester);
      await tapLabel(tester, 'Add document');
      await tester.pumpAndSettle();
      await tapLabel(tester, 'Take a photo');
      await waitFor(tester, () => find.text(l10n('en').cameraError).evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      expect(find.text('Open settings'), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Documents'), findsOneWidget);
    });
  });

  group('Check corners', () {
    testWidgets('a detector that gave up: Find the corners, full frame', (tester) async {
      detector.result = (_) => EdgeDetection(Corners.fullFrame(120, 160), 0.2, true);
      camera.shots.add(jpegOf(120, 160));
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await shoot(tester, 'en');
      expect(find.text('Find the corners'), findsOneWidget);
      expect(find.text(l10n('en').findCornersBody), findsOneWidget);
      expect(find.text('Check the corners'), findsNothing);
      await tapLabel(tester, 'Save document');
      await waitFor(tester, () => find.text('Skip for now').evaluate().isNotEmpty);
      await tapLabel(tester, 'Skip for now');
      await waitFor(tester, () => find.text('Words found on it').evaluate().isNotEmpty);
      await settleIo(tester);
      expect((await storedDocs(tester)).single.pages.single.corners, [0, 0, 1, 0, 1, 1, 0, 1]);
    });

    testWidgets('a detector answer that is not a quad in order becomes the full frame', (tester) async {
      detector.result = (_) => EdgeDetection(Corners([10, 10, 110, 150, 110, 10, 10, 150]), 0.95, false);
      camera.shots.add(jpegOf(120, 160));
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await shoot(tester, 'en');
      expect(find.text('Find the corners'), findsOneWidget);
      await tapLabel(tester, 'Save document');
      await waitFor(tester, () => find.text('Skip for now').evaluate().isNotEmpty);
      await tapLabel(tester, 'Skip for now');
      await waitFor(tester, () => find.text('Words found on it').evaluate().isNotEmpty);
      await settleIo(tester);
      expect((await storedDocs(tester)).single.pages.single.corners, [0, 0, 1, 0, 1, 1, 0, 1]);
    });

    testWidgets('a photo the detector cannot read is discarded with a plain message', (tester) async {
      detector.throwWith = const UnsupportedImageException('bad');
      camera.shots.add(jpegOf(120, 160));
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await tester.tap(find.widgetWithText(FilledButton, 'Take a photo'));
      await tester.pump();
      await waitFor(tester, () => find.text(l10n('en').photoUnreadable).evaluate().isNotEmpty);
      expect(find.byKey(const ValueKey('fake-preview')), findsOneWidget, reason: 'back to the camera');
      expect(find.text('Check the corners'), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await storedDocs(tester), isEmpty);
      expect(await blobCount(tester), 0);
    });

    testWidgets('dragging a corner is saved; Use whole photo resets all four', (tester) async {
      camera.shots.add(jpegOf(120, 160));
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await shoot(tester, 'en');
      await tester.drag(handle(0), const Offset(-20, -20));
      await tester.pump();
      await tapLabel(tester, 'Save document');
      await waitFor(tester, () => find.text('Skip for now').evaluate().isNotEmpty);
      await tapLabel(tester, 'Skip for now');
      await waitFor(tester, () => find.text('Words found on it').evaluate().isNotEmpty);
      await settleIo(tester);
      final c = (await storedDocs(tester)).single.pages.single.corners!;
      expect(c[0], lessThan(10 / 120), reason: 'top-left moved left');
      expect(c[1], lessThan(10 / 160), reason: 'and up');
      expect(c[2], closeTo(110 / 120, 1e-9), reason: 'the others did not move');
      expect(c[7], closeTo(148 / 160, 1e-9));
    });

    testWidgets('Use whole photo puts the corners on the photo edges', (tester) async {
      camera.shots.add(jpegOf(120, 160));
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await shoot(tester, 'en');
      await tapLabel(tester, 'Use whole photo');
      await tapLabel(tester, 'Save document');
      await waitFor(tester, () => find.text('Skip for now').evaluate().isNotEmpty);
      await tapLabel(tester, 'Skip for now');
      await waitFor(tester, () => find.text('Words found on it').evaluate().isNotEmpty);
      await settleIo(tester);
      expect((await storedDocs(tester)).single.pages.single.corners, [0, 0, 1, 0, 1, 1, 0, 1]);
    });

    testWidgets('a photo with EXIF orientation 6: corners are saved in the stored frame', (tester) async {
      // Stored 160x120, shown upright as 120x160.
      detector.result = (_) => EdgeDetection(Corners([16, 12, 144, 14, 140, 108, 20, 110]), 0.9, false);
      camera.shots.add(jpegOf(160, 120, orientation: 6));
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await shoot(tester, 'en');
      await tapLabel(tester, 'Save document');
      await waitFor(tester, () => find.text('Skip for now').evaluate().isNotEmpty);
      await tapLabel(tester, 'Skip for now');
      await waitFor(tester, () => find.text('Words found on it').evaluate().isNotEmpty);
      await settleIo(tester);
      final c = (await storedDocs(tester)).single.pages.single.corners!;
      final expected = [16 / 160, 12 / 120, 144 / 160, 14 / 120, 140 / 160, 108 / 120, 20 / 160, 110 / 120];
      for (var i = 0; i < 8; i++) {
        expect(c[i], closeTo(expected[i], 1e-9), reason: 'corner value $i');
      }
    });

    testWidgets('Retake discards the shot; cancelling the camera leaves nothing', (tester) async {
      camera.shots.add(jpegOf(120, 160));
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await shoot(tester, 'en');
      await tapLabel(tester, 'Retake');
      await waitFor(
        tester,
        () => find.byKey(const ValueKey('fake-preview')).evaluate().isNotEmpty,
      );
      expect(find.text('Page 1'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Documents'), findsOneWidget);
      expect(await storedDocs(tester), isEmpty);
      expect(await blobCount(tester), 0);
    });

    testWidgets('Retake on a chosen page replaces that page, keeping the order', (tester) async {
      final a = jpegOf(120, 160, seed: 1), b = jpegOf(120, 160, seed: 2), c = jpegOf(120, 160, seed: 3);
      camera.shots.addAll([a, b, c]);
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await shoot(tester, 'en');
      await tapLabel(tester, 'Add page');
      await waitFor(tester, () => find.byKey(const ValueKey('fake-preview')).evaluate().isNotEmpty);
      await shoot(tester, 'en');
      // Choose page 1 and retake it.
      await tapLabel(tester, 'Page 1');
      await tester.pump();
      expect(find.text('Page 1 of 2'), findsOneWidget);
      await tapLabel(tester, 'Retake');
      await waitFor(tester, () => find.byKey(const ValueKey('fake-preview')).evaluate().isNotEmpty);
      expect(find.text('Page 1'), findsOneWidget);
      await shoot(tester, 'en');
      expect(find.text('Page 1 of 2'), findsOneWidget);
      await tapLabel(tester, 'Save document');
      await waitFor(tester, () => find.text('Skip for now').evaluate().isNotEmpty);
      await tapLabel(tester, 'Skip for now');
      await waitFor(tester, () => find.text('Words found on it').evaluate().isNotEmpty);
      await settleIo(tester);
      final d = (await storedDocs(tester)).single;
      expect(await originalsOf(tester, d), [c, b]);
    });

    testWidgets('Cancel asks first; Keep carries on, Throw away saves nothing', (tester) async {
      camera.shots.add(jpegOf(120, 160));
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await shoot(tester, 'en');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Throw away this photo?'), findsOneWidget);
      await tester.tap(find.text('Keep the photos'));
      await tester.pumpAndSettle();
      expect(find.text('Check the corners'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Throw away'));
      await tester.pumpAndSettle();
      expect(find.text('Documents'), findsOneWidget);
      expect(await storedDocs(tester), isEmpty);
      expect(await blobCount(tester), 0);
      expect(detector.disposed, 1);
    });

    testWidgets('Save after the importer stopped: plain message, nothing saved', (tester) async {
      // The flow on its own, on a session this test can reach.
      final own = Harness(
        queueFactory: (v, d) => RecordingQueue(v, d),
        edgeDetectorFactory: () => detector,
      );
      addTearDown(own.dispose);
      camera.shots.add(jpegOf(120, 160));
      await tester.runAsync(() async {
        await own.seed();
        await own.session.unlock(testPassword);
      });
      await pumpScreen(
        tester,
        CaptureFlowScreen(session: own.session, cameraFactory: (_) => camera),
      );
      await waitFor(tester, () => find.byKey(const ValueKey('fake-preview')).evaluate().isNotEmpty);
      await shoot(tester, 'en');
      // The vault locks under the screen: the importer stops taking documents.
      await tester.runAsync(() => own.session.services!.importer.close());
      await tapLabel(tester, 'Save document');
      await waitFor(tester, () => find.text(l10n('en').notSavedLocked).evaluate().isNotEmpty);
      expect(find.text('Check the corners'), findsOneWidget);
      final saved = await tester.runAsync(() async {
        final vault = own.session.vault!;
        return (
          await DocumentRepository(vault).loadAll(),
          await vault.blobs.listIds(),
        );
      });
      expect(saved!.$1, isEmpty);
      expect(saved.$2, isEmpty);
    });

    testWidgets('a lock while reviewing drops the photos and writes nothing', (tester) async {
      camera.shots.add(jpegOf(120, 160));
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await shoot(tester, 'en');
      h.now += 181 * 1000;
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      await settleIo(tester);
      expect(find.text('Locked. Your documents are safe.'), findsOneWidget);
      expect(find.text('Check the corners'), findsNothing);
      expect(detector.disposed, 1);
      expect(await blobCount(tester), 0);
      expect(await storedDocs(tester), isEmpty);
    });
  });

  group('Rotate on Check corners (Task 18d-2)', () {
    Finder editor() => find.byType(CornerEditor);
    CornerEditor editorWidget(WidgetTester tester) => tester.widget<CornerEditor>(editor());
    Finder turned() => find.descendant(of: editor(), matching: find.byType(RotatedBox));
    // The default fake detector answer for a 120x160 photo (stored frame).
    const detected = [10.0, 10.0, 110.0, 12.0, 108.0, 150.0, 12.0, 148.0];

    testWidgets('a tap turns the photo, the circles stay on the same paper points, four taps are the start',
        (tester) async {
      camera.shots.add(jpegOf(120, 160));
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await shoot(tester, 'en');
      expect(find.text('Rotate'), findsOneWidget);
      expect(turned(), findsNothing);
      final start = List<double>.of(editorWidget(tester).corners);
      expect(start, detected);

      await tapLabel(tester, 'Rotate');
      await tester.pump();
      var e = editorWidget(tester);
      expect(e.quarterTurns, 1);
      expect(e.imageSize, const Size(160, 120));
      expect(tester.widget<RotatedBox>(turned()).quarterTurns, 1);
      // (x, y) -> (160 - y, x); corners named again as seen: TL is the old BL.
      expect(e.corners, [12, 12, 150, 10, 148, 110, 10, 108]);

      for (var i = 0; i < 3; i++) {
        await tapLabel(tester, 'Rotate');
        await tester.pump();
      }
      e = editorWidget(tester);
      expect(e.quarterTurns, 0);
      expect(turned(), findsNothing);
      for (var i = 0; i < 8; i++) {
        expect(e.corners[i], closeTo(start[i], 1e-9));
      }
    });

    testWidgets('Save stores the same stored corners as without turning, and the turn; the original is untouched',
        (tester) async {
      final shot = jpegOf(120, 160);
      camera.shots.add(shot);
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await shoot(tester, 'en');
      for (var i = 0; i < 5; i++) {
        await tapLabel(tester, 'Rotate');
      }
      await tapLabel(tester, 'Save document');
      await waitFor(tester, () => find.text('Skip for now').evaluate().isNotEmpty);
      await tapLabel(tester, 'Skip for now');
      await waitFor(tester, () => find.text('Words found on it').evaluate().isNotEmpty);
      await settleIo(tester);
      final d = (await storedDocs(tester)).single;
      final p = d.pages.single;
      expect(p.quarterTurns, 1, reason: '5 taps = 1');
      for (var i = 0; i < 8; i++) {
        expect(p.corners![i], closeTo(detected[i] / (i.isEven ? 120 : 160), 1e-9));
      }
      expect(await originalsOf(tester, d), [shot]);
    });

    testWidgets('a photo with EXIF 6: turning composes with it; the stored corners do not change',
        (tester) async {
      detector.result = (_) => EdgeDetection(Corners([16, 12, 144, 14, 140, 108, 20, 110]), 0.9, false);
      camera.shots.add(jpegOf(160, 120, orientation: 6));
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await shoot(tester, 'en');
      expect(editorWidget(tester).imageSize, const Size(120, 160));
      await tapLabel(tester, 'Rotate');
      await tester.pump();
      // 6 then one turn is orientation 3: shown 160x120 again.
      expect(editorWidget(tester).imageSize, const Size(160, 120));
      await tapLabel(tester, 'Rotate');
      await tapLabel(tester, 'Save document');
      await waitFor(tester, () => find.text('Skip for now').evaluate().isNotEmpty);
      await tapLabel(tester, 'Skip for now');
      await waitFor(tester, () => find.text('Words found on it').evaluate().isNotEmpty);
      await settleIo(tester);
      final p = (await storedDocs(tester)).single.pages.single;
      expect(p.quarterTurns, 2);
      final expected = [16 / 160, 12 / 120, 144 / 160, 14 / 120, 140 / 160, 108 / 120, 20 / 160, 110 / 120];
      for (var i = 0; i < 8; i++) {
        expect(p.corners![i], closeTo(expected[i], 1e-9), reason: 'corner value $i');
      }
    });

    testWidgets('Use whole photo after a turn gives the whole photo; Save stores the full frame', (tester) async {
      camera.shots.add(jpegOf(120, 160));
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await shoot(tester, 'en');
      await tapLabel(tester, 'Rotate');
      await tapLabel(tester, 'Use whole photo');
      await tester.pump();
      expect(editorWidget(tester).corners, [0, 0, 160, 0, 160, 120, 0, 120]);
      await tapLabel(tester, 'Save document');
      await waitFor(tester, () => find.text('Skip for now').evaluate().isNotEmpty);
      await tapLabel(tester, 'Skip for now');
      await waitFor(tester, () => find.text('Words found on it').evaluate().isNotEmpty);
      await settleIo(tester);
      final p = (await storedDocs(tester)).single.pages.single;
      expect(p.corners, [0, 0, 1, 0, 1, 1, 0, 1]);
      expect(p.quarterTurns, 1);
    });

    testWidgets('each page keeps its own turn; thumbnails are drawn turned; Retake starts at 0', (tester) async {
      camera.shots.addAll([jpegOf(120, 160, seed: 1), jpegOf(120, 160, seed: 2), jpegOf(120, 160, seed: 3)]);
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await shoot(tester, 'en');
      await tapLabel(tester, 'Rotate');
      await tapLabel(tester, 'Add page');
      await waitFor(tester, () => find.byKey(const ValueKey('fake-preview')).evaluate().isNotEmpty);
      await shoot(tester, 'en');
      expect(editorWidget(tester).quarterTurns, 0, reason: 'a new page starts at 0');
      // The first page's thumbnail is turned; the second one is not.
      expect(find.byType(RotatedBox), findsNWidgets(1));
      await tapLabel(tester, 'Page 1');
      await tester.pump();
      expect(editorWidget(tester).quarterTurns, 1);
      // Retake the turned page: the new photo starts at 0.
      await tapLabel(tester, 'Retake');
      await waitFor(tester, () => find.byKey(const ValueKey('fake-preview')).evaluate().isNotEmpty);
      await shoot(tester, 'en');
      expect(editorWidget(tester).quarterTurns, 0);
      expect(find.byType(RotatedBox), findsNothing);
      await tapLabel(tester, 'Save document');
      await waitFor(tester, () => find.text('Skip for now').evaluate().isNotEmpty);
      await tapLabel(tester, 'Skip for now');
      await waitFor(tester, () => find.text('Words found on it').evaluate().isNotEmpty);
      await settleIo(tester);
      final d = (await storedDocs(tester)).single;
      expect(d.pages.map((p) => p.quarterTurns), [0, 0]);
    });

    testWidgets('Rotate is off while saving', (tester) async {
      final l = l10n('en');
      camera.shots.add(jpegOf(120, 160));
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await shoot(tester, 'en');
      final page = tester.widget<CaptureReview>(find.byType(CaptureReview)).pages;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CaptureReview(
            pages: page,
            current: 0,
            busy: true,
            notice: null,
            onSelect: (_) {},
            onChanged: (_) {},
            onWholePhoto: () {},
            onRotate: () => fail('rotate while saving'),
            onAddPage: () {},
            onRetake: () {},
            onSave: () {},
            onCancel: () {},
          ),
        ),
      );
      await tester.pump();
      final button = find.ancestor(of: find.text(l.rotate), matching: find.byType(TextButton));
      expect(tester.widget<TextButton>(button).onPressed, isNull);
    });
  });

  group('layout', () {
    for (final lang in ['en', 'tl']) {
      testWidgets('review at 360 dp and 1.3x text in $lang: no overflow, big tap targets', (tester) async {
        final l = l10n(lang);
        camera.shots.addAll([jpegOf(120, 160, seed: 1), jpegOf(120, 160, seed: 2), jpegOf(120, 160, seed: 3)]);
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpApp(tester, lang: lang);
        await openCamera(tester, lang);
        await shoot(tester, lang);
        // Page 1 thumbnail must never overlap the Add page tile at 360 dp 1.3x.
        final thumb1 = tester.getRect(find.text(l.pageN(1)));
        final addTile = tester.getRect(find.text(l.addPage));
        expect(thumb1.right, lessThanOrEqualTo(addTile.left));
        if (lang == 'tl') {
          expect(l.addPage, 'Magdagdag');
        }
        await tapLabel(tester, l.addPage);
        await waitFor(tester, () => find.byKey(const ValueKey('fake-preview')).evaluate().isNotEmpty);
        await shoot(tester, lang);
        await tapLabel(tester, l.addPage);
        await waitFor(tester, () => find.byKey(const ValueKey('fake-preview')).evaluate().isNotEmpty);
        await shoot(tester, lang);
        expect(tester.takeException(), isNull);
        expectLabelledAndBigEnough(tester);
        for (var i = 0; i < 4; i++) {
          final s = tester.getSize(handle(i));
          expect(s.width, greaterThanOrEqualTo(48));
          expect(s.height, greaterThanOrEqualTo(48));
        }
      });
    }

    testWidgets('the viewfinder at 360 dp and 1.3x text has no overflow and a 58 dp shutter', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpApp(tester, lang: 'tl');
      await openCamera(tester, 'tl');
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.widgetWithText(FilledButton, l10n('tl').takePhoto)).height, greaterThanOrEqualTo(58));
      expectLabelledAndBigEnough(tester);
    });
  });

  group('permission denied: no retry loop (fix round 1, F1)', () {
    const denied = CameraProblem(CameraProblemKind.permissionDenied, 'CameraAccessDenied');

    Future<void> openDenied(WidgetTester tester) async {
      camera.openError = denied;
      await pumpApp(tester);
      await tapLabel(tester, 'Add document');
      await tester.pumpAndSettle();
      await tapLabel(tester, 'Take a photo');
      await waitFor(tester, () => find.text('Open settings').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
    }

    void state(WidgetTester tester, AppLifecycleState s) =>
        tester.binding.handleAppLifecycleStateChanged(s);

    testWidgets('the permission dialog closing (inactive, resumed) does not reopen the camera', (tester) async {
      await openDenied(tester);
      expect(camera.opened, 1);
      for (var i = 0; i < 5; i++) {
        state(tester, AppLifecycleState.inactive);
        state(tester, AppLifecycleState.resumed);
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(camera.opened, 1, reason: 'no retry on a bare resume');
      expect(find.text(l10n('en').cameraNotAllowedBody), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('after Open settings, going away and coming back reopens exactly once', (tester) async {
      await openDenied(tester);
      await tester.tap(find.text('Open settings'));
      await tester.pump();
      camera.openError = null;
      state(tester, AppLifecycleState.paused);
      state(tester, AppLifecycleState.resumed);
      await waitFor(tester, () => find.byKey(const ValueKey('fake-preview')).evaluate().isNotEmpty);
      expect(camera.opened, 2);
    });

    testWidgets('still denied after the trip: the explanation again and no loop', (tester) async {
      await openDenied(tester);
      await tester.tap(find.text('Open settings'));
      await tester.pump();
      state(tester, AppLifecycleState.paused);
      state(tester, AppLifecycleState.resumed);
      await waitFor(tester, () => camera.opened == 2);
      await tester.pumpAndSettle();
      expect(find.text(l10n('en').cameraNotAllowedBody), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        state(tester, AppLifecycleState.inactive);
        state(tester, AppLifecycleState.resumed);
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(camera.opened, 2);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });

  group('the no-lock hold covers only the live viewfinder (fix round 1, F2)', () {
    Future<void> idle(WidgetTester tester, Duration d) async {
      h.now += d.inMilliseconds;
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    }

    final locked = find.text('Locked. Your documents are safe.');

    testWidgets('a camera error screen locks after 181 s', (tester) async {
      camera.openError = const CameraProblem(CameraProblemKind.failed, 'cameraNotFound');
      await pumpApp(tester);
      await tapLabel(tester, 'Add document');
      await tester.pumpAndSettle();
      await tapLabel(tester, 'Take a photo');
      await waitFor(tester, () => find.text(l10n('en').cameraError).evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      await idle(tester, const Duration(seconds: 181));
      expect(locked, findsOneWidget);
    });

    testWidgets('the denied screen locks after 181 s', (tester) async {
      camera.openError = const CameraProblem(CameraProblemKind.permissionDenied);
      await pumpApp(tester);
      await tapLabel(tester, 'Add document');
      await tester.pumpAndSettle();
      await tapLabel(tester, 'Take a photo');
      await waitFor(tester, () => find.text('Open settings').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      await idle(tester, const Duration(seconds: 181));
      expect(locked, findsOneWidget);
    });

    testWidgets('a live viewfinder for 10 minutes does not lock; 180 s after the shot does', (tester) async {
      camera.shots.add(jpegOf(120, 160));
      await pumpApp(tester);
      await openCamera(tester, 'en');
      await idle(tester, const Duration(minutes: 10));
      expect(find.byKey(const ValueKey('fake-preview')), findsOneWidget);
      await shoot(tester, 'en');
      await idle(tester, const Duration(seconds: 181));
      expect(locked, findsOneWidget);
    });

    testWidgets('viewfinder in the background for 185 s locks', (tester) async {
      await pumpApp(tester);
      await openCamera(tester, 'en');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(); // the hold is given back now, before time moves
      await idle(tester, const Duration(seconds: 185));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(locked, findsOneWidget);
    });

    testWidgets('a short pause with the viewfinder open does not lock, and the hold returns', (tester) async {
      await pumpApp(tester);
      await openCamera(tester, 'en');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(); // the hold is given back now, before time moves
      await idle(tester, const Duration(seconds: 10));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('fake-preview')), findsOneWidget);
      await idle(tester, const Duration(minutes: 10));
      expect(find.byKey(const ValueKey('fake-preview')), findsOneWidget, reason: 'held again after the resume');
    });

    testWidgets('the Open settings trip of 10 minutes does not lock', (tester) async {
      camera.openError = const CameraProblem(CameraProblemKind.permissionDenied);
      await pumpApp(tester);
      await tapLabel(tester, 'Add document');
      await tester.pumpAndSettle();
      await tapLabel(tester, 'Take a photo');
      await waitFor(tester, () => find.text('Open settings').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open settings'));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(); // the hold is given back now, before time moves
      await idle(tester, const Duration(minutes: 10));
      expect(locked, findsNothing);
      camera.openError = null;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await waitFor(tester, () => find.byKey(const ValueKey('fake-preview')).evaluate().isNotEmpty);
    });
  });

  testWidgets('a lock empties the image cache, so decoded photos do not stay in memory (M5)', (tester) async {
    camera.shots.add(jpegOf(120, 160));
    await pumpApp(tester);
    await openCamera(tester, 'en');
    await shoot(tester, 'en');
    final ctx = tester.element(find.byType(Scaffold).first);
    await tester.runAsync(() => precacheImage(MemoryImage(jpegOf(60, 80)), ctx));
    expect(PaintingBinding.instance.imageCache.currentSize, greaterThan(0));
    h.now += 181 * 1000;
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Locked. Your documents are safe.'), findsOneWidget);
    expect(PaintingBinding.instance.imageCache.currentSize, 0);
    expect(PaintingBinding.instance.imageCache.liveImageCount, 0);
  });
}

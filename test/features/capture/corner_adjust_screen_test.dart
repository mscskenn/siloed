// Task 16 (ruling 16): the single-page Check corners screen, and the helper
// that redoes a saved page with the corners it returns.
import 'dart:typed_data';

import 'package:dockeeper/ai/cleanup_engine.dart';
import 'package:dockeeper/ai/heic_decoder.dart';
import 'package:dockeeper/ai/processing_queue.dart';
import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/capture/check_page_corners.dart';
import 'package:dockeeper/features/capture/corner_adjust_screen.dart';
import 'package:dockeeper/features/capture/corner_handles.dart';
import 'package:dockeeper/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../import/import_fakes.dart';
import '../ui_helpers.dart';
import 'capture_fakes.dart';

/// Opens the screen from a button and keeps what it returns.
class _Opener extends StatelessWidget {
  const _Opener(this.image, this.initial, this.results, {this.low = false});
  final Uint8List image;
  final Corners initial;
  final List<CornerChoice?> results;
  final bool low;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () async => results.add(
          await Navigator.of(context).push<CornerChoice>(
            MaterialPageRoute(
              builder: (_) => CornerAdjustScreen(image: image, initial: initial, lowConfidence: low),
            ),
          ),
        ),
        child: const Text('open'),
      ),
    ),
  );
}

class _OpenerTurned extends StatelessWidget {
  const _OpenerTurned(this.image, this.initial, this.results, this.turns);
  final Uint8List image;
  final Corners initial;
  final List<CornerChoice?> results;
  final int turns;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () async => results.add(
          await Navigator.of(context).push<CornerChoice>(
            MaterialPageRoute(
              builder: (_) => CornerAdjustScreen(image: image, initial: initial, initialQuarterTurns: turns),
            ),
          ),
        ),
        child: const Text('open'),
      ),
    ),
  );
}

class _RedoQueue extends RecordingQueue {
  _RedoQueue(super.vault, super.docs);

  final calls = <(String, int, Corners?)>[];
  Object? throwWith;
  String? recordError;

  final turns = <int?>[];

  @override
  Future<void> reprocessPage(String documentId, int pageIndex, {Corners? corners, int? quarterTurns}) async {
    turns.add(quarterTurns);
    calls.add((documentId, pageIndex, corners));
    final t = throwWith;
    if (t != null) throw t;
    final e = recordError;
    if (e != null) {
      await docs_.update(documentId, (d) => d.pages[pageIndex].processingError = e);
    }
  }

  late DocumentRepository docs_;
}

class _FakeHeic implements HeicDecoder {
  _FakeHeic(this.jpeg);
  final Uint8List jpeg;
  int calls = 0;
  @override
  Future<Uint8List> toJpeg(Uint8List heic) async {
    calls++;
    return jpeg;
  }
}

void main() {
  AppLocalizations l10n(String lang) => lookupAppLocalizations(Locale(lang));

  group('CornerAdjustScreen', () {
    testWidgets('Save corners returns the corners in the stored frame', (tester) async {
      final results = <CornerChoice?>[];
      // Stored 160x120, EXIF 6: shown upright as 120x160.
      final image = jpegOf(160, 120, orientation: 6);
      await pumpScreen(tester, _Opener(image, Corners([16, 12, 144, 14, 140, 108, 20, 110]), results));
      await tester.tap(find.text('open'));
      await tester.pump();
      await waitFor(tester, () => find.text('Save corners').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      expect(find.text('Check the corners'), findsOneWidget);
      expect(find.text('Add page'), findsNothing, reason: 'single page: no pages row');
      expect(find.text('Retake'), findsNothing);
      expect(find.text('Use whole photo'), findsOneWidget);
      await tester.tap(find.text('Save corners'));
      await tester.pumpAndSettle();
      final c = results.single!.corners.xy;
      final expected = [16, 12, 144, 14, 140, 108, 20, 110];
      for (var i = 0; i < 8; i++) {
        expect(c[i], closeTo(expected[i], 1e-9), reason: 'corner value $i');
      }
    });

    testWidgets('both Cancel buttons return null', (tester) async {
      final results = <CornerChoice?>[];
      await pumpScreen(tester, _Opener(jpegOf(120, 160), Corners.fullFrame(120, 160), results));
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text('open'));
        await tester.pump();
        await waitFor(tester, () => find.text('Save corners').evaluate().isNotEmpty);
        await tester.pumpAndSettle();
        expect(find.text('Cancel'), findsNWidgets(2), reason: 'top-left and bottom-left');
        await tester.tap(find.text('Cancel').at(i));
        await tester.pumpAndSettle();
      }
      expect(results, [null, null]);
    });

    testWidgets('a dragged corner and Use whole photo', (tester) async {
      final results = <CornerChoice?>[];
      await pumpScreen(tester, _Opener(jpegOf(120, 160), Corners([10, 10, 110, 12, 108, 150, 12, 148]), results));
      await tester.tap(find.text('open'));
      await tester.pump();
      await waitFor(tester, () => find.text('Save corners').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      await tester.drag(find.byKey(const ValueKey('corner-handle-2')), const Offset(0, 40));
      await tester.pump();
      await tester.tap(find.text('Save corners'));
      await tester.pumpAndSettle();
      expect(results.single!.corners.xy[4], closeTo(108, 1e-9));
      expect(results.single!.corners.xy[5], greaterThan(150));
      expect(results.single!.corners.xy.sublist(0, 4), [10, 10, 110, 12]);

      await tester.tap(find.text('open'));
      await tester.pump();
      await waitFor(tester, () => find.text('Save corners').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      await tapLabel(tester, 'Use whole photo');
      await tester.pump();
      await tester.tap(find.text('Save corners'));
      await tester.pumpAndSettle();
      expect(results.last!.corners.xy, [0, 0, 120, 0, 120, 160, 0, 160]);
    });

    testWidgets('low confidence says Find the corners; a corner move clears it', (tester) async {
      final results = <CornerChoice?>[];
      await pumpScreen(
        tester,
        _Opener(jpegOf(120, 160), Corners.fullFrame(120, 160), results, low: true),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await waitFor(tester, () => find.text('Find the corners').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      await tester.drag(find.byKey(const ValueKey('corner-handle-0')), const Offset(30, 30));
      await tester.pump();
      expect(find.text('Check the corners'), findsOneWidget);
    });

    testWidgets('layout at 360 dp and 1.3x text in Tagalog', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final results = <CornerChoice?>[];
      await pumpScreen(
        tester,
        _Opener(jpegOf(120, 160), Corners.fullFrame(120, 160), results),
        lang: 'tl',
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await waitFor(tester, () => find.text(l10n('tl').saveCorners).evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expectLabelledAndBigEnough(tester);
    });
  });

  group('CornerAdjustScreen Rotate (Task 18d-2)', () {
    Future<void> open(WidgetTester tester) async {
      await tester.tap(find.text('open'));
      await tester.pump();
      await waitFor(tester, () => find.text('Save corners').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
    }

    const start = [10.0, 10.0, 110.0, 12.0, 108.0, 150.0, 12.0, 148.0];

    testWidgets('starts in initialQuarterTurns with the circles on the same paper points', (tester) async {
      final results = <CornerChoice?>[];
      await pumpScreen(
        tester,
        _OpenerTurned(jpegOf(120, 160), Corners(start), results, 1),
      );
      await open(tester);
      final e = tester.widget<CornerEditor>(find.byType(CornerEditor));
      expect(e.quarterTurns, 1);
      expect(e.imageSize, const Size(160, 120));
      expect(e.corners, [12, 12, 150, 10, 148, 110, 10, 108]);
    });

    testWidgets('Rotate then Save pops the turn and the unchanged stored corners; Cancel pops null', (tester) async {
      final results = <CornerChoice?>[];
      await pumpScreen(tester, _Opener(jpegOf(120, 160), Corners(start), results));
      await open(tester);
      await tapLabel(tester, 'Rotate');
      await tester.pump();
      expect(tester.widget<CornerEditor>(find.byType(CornerEditor)).quarterTurns, 1);
      await tester.tap(find.text('Save corners'));
      await tester.pumpAndSettle();
      expect(results.single!.quarterTurns, 1);
      for (var i = 0; i < 8; i++) {
        expect(results.single!.corners.xy[i], closeTo(start[i], 1e-9));
      }
      await open(tester);
      await tapLabel(tester, 'Rotate');
      await tester.tap(find.text('Cancel').first);
      await tester.pumpAndSettle();
      expect(results.last, isNull);
    });

    testWidgets('four taps give back the start; Use whole photo uses the turned frame', (tester) async {
      final results = <CornerChoice?>[];
      await pumpScreen(tester, _Opener(jpegOf(120, 160), Corners(start), results));
      await open(tester);
      for (var i = 0; i < 4; i++) {
        await tapLabel(tester, 'Rotate');
        await tester.pump();
      }
      final e = tester.widget<CornerEditor>(find.byType(CornerEditor));
      expect(e.quarterTurns, 0);
      for (var i = 0; i < 8; i++) {
        expect(e.corners[i], closeTo(start[i], 1e-9));
      }
      await tapLabel(tester, 'Rotate');
      await tapLabel(tester, 'Use whole photo');
      await tester.tap(find.text('Save corners'));
      await tester.pumpAndSettle();
      expect(results.single!.corners.xy, [0, 0, 120, 0, 120, 160, 0, 160]);
      expect(results.single!.quarterTurns, 1);
    });

    for (final lang in ['en', 'tl']) {
      testWidgets('layout at 360 dp and 1.3x in $lang: Rotate and Use whole photo wrap without overflow', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpScreen(
          tester,
          _Opener(jpegOf(120, 160), Corners(start), <CornerChoice?>[]),
          lang: lang,
        );
        await tester.tap(find.text('open'));
        await tester.pump();
        await waitFor(tester, () => find.text(l10n(lang).saveCorners).evaluate().isNotEmpty);
        await tester.pumpAndSettle();
        expect(find.text(l10n(lang).rotate), findsOneWidget);
        expect(tester.takeException(), isNull);
        expectLabelledAndBigEnough(tester);
      });
    }
  });

  group('checkPageCorners', () {
    late Harness h;
    late _RedoQueue queue;
    late String docId;
    final shown = <CheckCornersResult>[];
    _FakeHeic? heicValue;
    var pageIdx = 0;

    Future<void> setUpDoc(WidgetTester tester, {String mime = 'image/jpeg', Uint8List? bytes, List<double>? corners, bool check = false, int turns = 0}) async {
      h = Harness(queueFactory: (v, d) => queue = _RedoQueue(v, d)..docs_ = d);
      await tester.runAsync(() async {
        await h.seed();
        await h.session.unlock(testPassword);
        final blob = await h.session.vault!.blobs.put(bytes ?? jpegOf(120, 160));
        final doc = KeeperDocument(
          id: 'doc-1',
          pages: [DocPage(originalBlobId: blob, originalMime: mime, corners: corners, needsCornerCheck: check, quarterTurns: turns)],
          source: '',
          category: 'other',
          total: '',
          addedAtMs: 1,
        );
        await h.session.services!.docs.save(doc);
        docId = doc.id;
      });
      shown.clear();
      await pumpScreen(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async => shown.add(
                  await checkPageCorners(
                    context,
                    session: h.session,
                    documentId: docId,
                    pageIndex: pageIdx,
                    heic: heicValue,
                  ),
                ),
                child: const Text('check'),
              ),
            ),
          ),
        ),
      );
    }

    Future<void> openAndSave(WidgetTester tester) async {
      await tester.tap(find.text('check'));
      await tester.pump();
      await waitFor(tester, () => find.text('Save corners').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save corners'));
      await tester.pump();
      await waitFor(tester, () => shown.isNotEmpty);
      await tester.pumpAndSettle();
    }


    setUp(() {
      heicValue = null;
      pageIdx = 0;
    });
    tearDown(() => h.dispose());

    testWidgets('saved corners go to reprocessPage in stored pixels, and it is awaited', (tester) async {
      await setUpDoc(tester, corners: [0.1, 0.1, 0.9, 0.1, 0.9, 0.9, 0.1, 0.9]);
      await openAndSave(tester);
      expect(shown, [CheckCornersResult.saved]);
      final (id, index, corners) = queue.calls.single;
      expect((id, index), ('doc-1', 0));
      final c = corners!.xy;
      for (var i = 0; i < 8; i++) {
        expect(c[i], closeTo([12, 16, 108, 16, 108, 144, 12, 144][i], 1e-6));
      }
    });

    testWidgets('the page turn goes to the screen and back to reprocessPage (turn only, corners unchanged)', (tester) async {
      await setUpDoc(tester, corners: [0.1, 0.1, 0.9, 0.1, 0.9, 0.9, 0.1, 0.9], turns: 3);
      await tester.tap(find.text('check'));
      await tester.pump();
      await waitFor(tester, () => find.text('Save corners').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      expect(tester.widget<CornerEditor>(find.byType(CornerEditor)).quarterTurns, 3);
      await tapLabel(tester, 'Rotate');
      await tester.tap(find.text('Save corners'));
      await tester.pump();
      await waitFor(tester, () => shown.isNotEmpty);
      await tester.pumpAndSettle();
      expect(shown, [CheckCornersResult.saved]);
      expect(queue.turns.single, 0, reason: '3 + 1 turns');
      final c = queue.calls.single.$3!.xy;
      for (var i = 0; i < 8; i++) {
        expect(c[i], closeTo([12, 16, 108, 16, 108, 144, 12, 144][i], 1e-6));
      }
    });

    testWidgets('Save after only a turn is allowed and redoes the page', (tester) async {
      await setUpDoc(tester, corners: [0.1, 0.1, 0.9, 0.1, 0.9, 0.9, 0.1, 0.9]);
      await tester.tap(find.text('check'));
      await tester.pump();
      await waitFor(tester, () => find.text('Save corners').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      await tapLabel(tester, 'Rotate');
      await tester.tap(find.text('Save corners'));
      await tester.pump();
      await waitFor(tester, () => shown.isNotEmpty);
      await tester.pumpAndSettle();
      expect(queue.turns.single, 1);
      expect(queue.calls, hasLength(1));
    });

    testWidgets('a page with no corners starts at the whole photo', (tester) async {
      await setUpDoc(tester);
      await openAndSave(tester);
      expect(queue.calls.single.$3!.xy, [0, 0, 120, 0, 120, 160, 0, 160]);
    });

    testWidgets('a processing error recorded in the page shows the plain message', (tester) async {
      await setUpDoc(tester);
      queue.recordError = 'StateError: boom';
      await openAndSave(tester);
      expect(shown, [CheckCornersResult.failed]);
      expect(find.text(l10n('en').couldNotProcessPage), findsOneWidget);
    });

    testWidgets('the queue closing says nothing was saved', (tester) async {
      await setUpDoc(tester);
      queue.throwWith = const QueueClosedException();
      await openAndSave(tester);
      expect(shown, [CheckCornersResult.failed]);
      expect(find.text(l10n('en').notSavedLocked), findsOneWidget);
    });

    testWidgets('Cancel redoes nothing', (tester) async {
      await setUpDoc(tester);
      await tester.tap(find.text('check'));
      await tester.pump();
      await waitFor(tester, () => find.text('Save corners').evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel').last);
      await tester.pump();
      await waitFor(tester, () => shown.isNotEmpty);
      expect(shown, [CheckCornersResult.cancelled]);
      expect(queue.calls, isEmpty);
    });

    testWidgets('a HEIC page is shown through the HEIC decoder', (tester) async {
      heicValue = _FakeHeic(jpegOf(120, 160));
      await setUpDoc(tester, mime: 'image/heic', bytes: Uint8List.fromList([0, 0, 0, 24, 102, 116, 121, 112, 104, 101, 105, 99]));
      await openAndSave(tester);
      expect(heicValue!.calls, 1);
      expect(shown, [CheckCornersResult.saved]);
      expect(queue.calls.single.$3!.xy, [0, 0, 120, 0, 120, 160, 0, 160]);
    });

    testWidgets('a lock right after the page is requested: no screen, the locked message (F4)', (tester) async {
      await setUpDoc(tester);
      await tester.tap(find.text('check'));
      h.session.lock(); // before the first await of the helper finishes
      await tester.pump();
      await waitFor(tester, () => shown.isNotEmpty);
      expect(shown, [CheckCornersResult.failed]);
      expect(find.text(l10n('en').notSavedLocked), findsOneWidget);
      expect(find.text('Save corners'), findsNothing);
      expect(queue.calls, isEmpty);
    });

    testWidgets('a page index that is not there says the document is gone, no RangeError', (tester) async {
      pageIdx = 5;
      await setUpDoc(tester);
      await tester.tap(find.text('check'));
      await tester.pump();
      await waitFor(tester, () => shown.isNotEmpty);
      expect(shown, [CheckCornersResult.failed]);
      expect(find.text(l10n('en').documentGone), findsOneWidget);
      expect(find.text(l10n('en').notSavedLocked), findsNothing);
    });
  });
}

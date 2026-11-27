import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/vault/vault.dart';
import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/features/common/info_box.dart';
import 'package:dockeeper/features/common/warn_box.dart';
import 'package:dockeeper/features/details/details_screen.dart';
import 'package:dockeeper/features/import/import_service.dart' show importLimitBytes;
import 'package:dockeeper/features/import/incoming_share_port.dart';
import 'package:dockeeper/features/import/shared_import_screen.dart';
import 'package:dockeeper/features/library/filter_contents.dart';
import 'package:dockeeper/features/library/library_format.dart';
import 'package:dockeeper/features/unlock/session_controller.dart';
import 'package:dockeeper/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../document_view/document_support.dart';
import '../ui_helpers.dart';

Uint8List _pdfBytes({String? keywords}) {
  final body = keywords == null
      ? '%PDF-1.4\n1 0 obj\n<< /Type /Catalog >>\nendobj\n%%EOF\n'
      : '%PDF-1.4\n1 0 obj\n<< /Keywords ($keywords) >>\nendobj\n%%EOF\n';
  return Uint8List.fromList(body.codeUnits);
}

Uint8List _jpegBytes() =>
    Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, ...List.filled(64, 0x11)]);

Uint8List _pngBytes() => Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  ...List.filled(64, 0x22),
]);

Uint8List _docxZipBytes() =>
    Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, ...List.filled(64, 0x33)]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PlatformIncomingSharePort', () {
    const channel = MethodChannel('dockeeper/incoming_share');
    const codec = StandardMethodCodec();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    test('takeInitial returns null when plugin is missing (no channel mock)', () async {
      messenger.setMockMethodCallHandler(channel, null);
      final port = PlatformIncomingSharePort();
      addTearDown(port.dispose);

      expect(await port.takeInitial(), isNull);
    });

    test('takeInitial returns null when platform returns null', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'takePendingShare');
        return null;
      });
      final port = PlatformIncomingSharePort();
      addTearDown(port.dispose);

      expect(await port.takeInitial(), isNull);
    });

    test('takeInitial decodes valid share with bytes and extraText', () async {
      final pdf = _pdfBytes();
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'takePendingShare');
        return <String, Object?>{
          'fileName': 'resibilis-001.pdf',
          'bytes': pdf,
          'extraText': 'siloed:v1 {"source":"Resibilis"}',
          'error': null,
        };
      });
      final port = PlatformIncomingSharePort();
      addTearDown(port.dispose);

      final share = await port.takeInitial();
      expect(share, isNotNull);
      expect(share!.fileName, 'resibilis-001.pdf');
      expect(share.bytes, pdf);
      expect(share.extraText, 'siloed:v1 {"source":"Resibilis"}');
      expect(share.error, isNull);
    });

    test('takeInitial decodes too_large and unreadable errors', () async {
      Object? nextResponse = <String, Object?>{
        'fileName': 'big.pdf',
        'bytes': null,
        'extraText': null,
        'error': 'too_large',
      };
      messenger.setMockMethodCallHandler(channel, (_) async => nextResponse);
      final port = PlatformIncomingSharePort();
      addTearDown(port.dispose);

      final tooLarge = await port.takeInitial();
      expect(tooLarge?.fileName, 'big.pdf');
      expect(tooLarge?.bytes, isNull);
      expect(tooLarge?.error, IncomingShareError.tooLarge);

      nextResponse = <String, Object?>{
        'fileName': 'broken.pdf',
        'bytes': null,
        'extraText': null,
        'error': 'unreadable',
      };
      final unreadable = await port.takeInitial();
      expect(unreadable?.fileName, 'broken.pdf');
      expect(unreadable?.error, IncomingShareError.unreadable);
    });

    test('onIncomingShare pushes decoded shares to onShare and dispose clears handler', () async {
      final port = PlatformIncomingSharePort();
      final received = <IncomingShare>[];
      final sub = port.onShare.listen(received.add);
      addTearDown(() async {
        await sub.cancel();
        port.dispose();
      });

      final pdf = _pdfBytes();
      await messenger.handlePlatformMessage(
        channel.name,
        codec.encodeMethodCall(
          MethodCall('onIncomingShare', <String, Object?>{
            'fileName': 'warm.pdf',
            'bytes': pdf,
            'extraText': 'siloed:v1 {"total":"125.00"}',
            'error': null,
          }),
        ),
        (_) {},
      );

      expect(received, hasLength(1));
      expect(received.single.fileName, 'warm.pdf');
      expect(received.single.bytes, pdf);
      expect(received.single.extraText, 'siloed:v1 {"total":"125.00"}');
      expect(received.single.error, isNull);

      port.dispose();
      expect(await port.takeInitial(), isNull);

      // Sending after dispose must not add more events or throw.
      await messenger.handlePlatformMessage(
        channel.name,
        codec.encodeMethodCall(
          MethodCall('onIncomingShare', <String, Object?>{
            'fileName': 'after-dispose.pdf',
            'bytes': pdf,
            'extraText': null,
            'error': null,
          }),
        ),
        (_) {},
      );
      expect(received, hasLength(1));
    });
  });

  group('SharedImportScreen', () {
    late DocRig rig;
    final todayNoon = DateTime(2026, 11, 27, 12);

    setUp(() {
      rig = DocRig();
      rig.h.now = todayNoon.millisecondsSinceEpoch;
    });

    tearDown(() => rig.dispose());

    AppLocalizations l10n([String lang = 'en']) =>
        lookupAppLocalizations(Locale(lang));

    Future<bool> openSharedImport(
      WidgetTester tester,
      IncomingShare share, {
      String lang = 'en',
      double textScale = 1.0,
      List<bool>? poppedLog,
    }) async {
      var popped = false;
      setWindow(tester);
      await tester.pumpWidget(
        testApp(
          lang: lang,
          textScale: textScale,
          home: _ShareLauncher(
            session: rig.h.session,
            share: share,
            onPopped: () {
              popped = true;
              poppedLog?.add(true);
            },
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('open'));
      await settleView(tester);
      return popped;
    }

    testWidgets(
      '1. valid PDF shows confirmation first, and tapping Cancel writes nothing',
      (tester) async {
        await tester.runAsync(() => rig.unlock());
        final popped = <bool>[];
        await openSharedImport(
          tester,
          IncomingShare(fileName: 'resibilis-001.pdf', bytes: _pdfBytes()),
          poppedLog: popped,
        );

        final l = l10n();
        expect(find.text(l.addDocument), findsWidgets);
        expect(find.text(l.importConfirmOne), findsOneWidget);
        expect(find.text('resibilis-001.pdf'), findsOneWidget);
        expect(find.byIcon(Icons.picture_as_pdf_outlined), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, l.importAddOne),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(OutlinedButton, l.cancel),
          findsOneWidget,
        );
        expectLabelledAndBigEnough(tester);

        expect(await tester.runAsync(() => rig.docs.loadAll()), isEmpty);
        expect(await tester.runAsync(() => rig.vault.blobs.listIds()), isEmpty);
        expect(popped, isEmpty);

        await tester.tap(find.widgetWithText(OutlinedButton, l.cancel));
        await settleView(tester);

        expect(popped, [true]);
        expect(find.text('open'), findsOneWidget);
        expect(await tester.runAsync(() => rig.docs.loadAll()), isEmpty);
        expect(await tester.runAsync(() => rig.vault.blobs.listIds()), isEmpty);
        expect(rig.queue.enqueued, isEmpty);
      },
    );

    testWidgets(
      '2. confirming valid PDF with siloed:v1 metadata imports, opens DetailsScreen prefilled, and saves on confirmation',
      (tester) async {
        await tester.runAsync(() => rig.unlock());
        final pdf = _pdfBytes(
          keywords:
              'siloed:v1 {"source":"Resibilis","total":"450.00","category":"receipt","date":"2026-11-25"}',
        );
        final popped = <bool>[];
        await openSharedImport(
          tester,
          IncomingShare(fileName: 'resibilis-001.pdf', bytes: pdf),
          poppedLog: popped,
        );

        final l = l10n();
        await tester.tap(find.widgetWithText(FilledButton, l.importAddOne));
        await tester.pump();

        await waitFor(
          tester,
          () => find.byType(DetailsScreen).evaluate().isNotEmpty,
        );
        await waitFor(
          tester,
          () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
        );
        await settleView(tester);

        expect(
          find.widgetWithText(InfoBox, l.detailsPrefilledNote),
          findsOneWidget,
        );
        expect(
          tester.widget<TextField>(find.byType(TextField).first).controller!.text,
          'Resibilis',
        );
        expect(
          tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
          '450.00',
        );
        expect(
          tester
              .widget<FilterChipButton>(
                find.widgetWithText(FilterChipButton, l.categoryReceipt),
              )
              .selected,
          isTrue,
        );
        final expectedDateMs = DateTime(2026, 11, 25).millisecondsSinceEpoch;
        expect(
          find.text(formatDocDate(const Locale('en'), expectedDateMs)),
          findsOneWidget,
        );

        await tapLabel(tester, l.save);
        await waitFor(
          tester,
          () => find.text(l.importDoneTitle).evaluate().isNotEmpty,
        );
        await settleView(tester);

        expect(find.text(l.importDoneCount(1)), findsOneWidget);
        expect(find.text(l.importGalleryReminder), findsNothing);
        expectLabelledAndBigEnough(tester);

        final docs = await tester.runAsync(() => rig.docs.loadAll());
        expect(docs, hasLength(1));
        final saved = docs!.single;
        expect(saved.source, 'Resibilis');
        expect(saved.total, '450.00');
        expect(saved.category, 'receipt');
        expect(saved.documentDateMs, expectedDateMs);
        expect(saved.sourcePdfBlobId, isNotNull);
        expect(saved.pages.single.originalMime, 'application/pdf');
        expect(saved.pages.single.originalBlobId, saved.sourcePdfBlobId);
        final storedBytes = await tester.runAsync(
          () => rig.vault.blobs.get(saved.sourcePdfBlobId!),
        );
        expect(storedBytes, pdf);
        expect(rig.queue.enqueued, [saved.id]);

        await tapLabel(tester, l.importDone);
        await settleView(tester);
        expect(popped, [true]);
      },
    );

    testWidgets(
      '3. confirming valid PDF with no metadata imports and opens blank DetailsScreen',
      (tester) async {
        await tester.runAsync(() => rig.unlock());
        final pdf = _pdfBytes();
        await openSharedImport(
          tester,
          IncomingShare(fileName: 'plain.pdf', bytes: pdf),
        );

        final l = l10n();
        await tester.tap(find.widgetWithText(FilledButton, l.importAddOne));
        await tester.pump();
        await waitFor(
          tester,
          () => find.byType(DetailsScreen).evaluate().isNotEmpty,
        );
        await waitFor(
          tester,
          () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
        );
        await settleView(tester);

        expect(find.text(l.detailsPrefilledNote), findsNothing);
        expect(
          tester.widget<TextField>(find.byType(TextField).first).controller!.text,
          '',
        );
        expect(
          tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
          '',
        );

        await tapLabel(tester, l.skipForNow);
        await waitFor(
          tester,
          () => find.text(l.importDoneTitle).evaluate().isNotEmpty,
        );
        await settleView(tester);

        expect(find.text(l.importDoneCount(1)), findsOneWidget);
        final docs = await tester.runAsync(() => rig.docs.loadAll());
        expect(docs, hasLength(1));
        final saved = docs!.single;
        expect(saved.source, '');
        expect(saved.total, '');
        expect(saved.category, 'other');
        expect(saved.documentDateMs, isNull);
        expect(
          await tester.runAsync(
            () => rig.vault.blobs.get(saved.sourcePdfBlobId!),
          ),
          pdf,
        );
      },
    );

    testWidgets(
      '4. rejects CSV bytes spoofed as application/pdf before confirmation',
      (tester) async {
        await tester.runAsync(() => rig.unlock());
        final csvBytes = Uint8List.fromList('item,price\nCoffee,120\n'.codeUnits);
        final popped = <bool>[];
        await openSharedImport(
          tester,
          IncomingShare(fileName: 'receipt.csv', bytes: csvBytes),
          poppedLog: popped,
        );

        final l = l10n();
        expect(
          find.widgetWithText(WarnBox, l.sharedOnlyPdf),
          findsOneWidget,
        );
        expect(find.text(l.importConfirmOne), findsNothing);
        expect(find.widgetWithText(FilledButton, l.importAddOne), findsNothing);
        expect(find.byType(DetailsScreen), findsNothing);
        expectLabelledAndBigEnough(tester);

        expect(await tester.runAsync(() => rig.docs.loadAll()), isEmpty);
        expect(await tester.runAsync(() => rig.vault.blobs.listIds()), isEmpty);

        await tapLabel(tester, l.importDone);
        await settleView(tester);
        expect(popped, [true]);
      },
    );

    testWidgets(
      '5. rejects PNG/JPEG/DOCX bytes shared to PDF-only flow',
      (tester) async {
        await tester.runAsync(() => rig.unlock());
        final l = l10n();
        final cases = <(String, Uint8List)>[
          ('photo.jpg', _jpegBytes()),
          ('image.png', _pngBytes()),
          ('doc.docx', _docxZipBytes()),
          ('spoofed.pdf', _docxZipBytes()),
        ];

        for (final (name, bytes) in cases) {
          final popped = <bool>[];
          await openSharedImport(
            tester,
            IncomingShare(fileName: name, bytes: bytes),
            poppedLog: popped,
          );
          expect(
            find.widgetWithText(WarnBox, l.sharedOnlyPdf),
            findsOneWidget,
            reason: name,
          );
          expect(find.widgetWithText(FilledButton, l.importAddOne), findsNothing);
          expect(await tester.runAsync(() => rig.docs.loadAll()), isEmpty);
          expect(await tester.runAsync(() => rig.vault.blobs.listIds()), isEmpty);

          await tapLabel(tester, l.importDone);
          await settleView(tester);
          expect(popped, [true]);
        }
      },
    );

    testWidgets(
      '6. handles IncomingShareError.tooLarge and bytes exceeding importLimitBytes',
      (tester) async {
        await tester.runAsync(() => rig.unlock());
        final l = l10n();

        await openSharedImport(
          tester,
          const IncomingShare(
            fileName: 'big.pdf',
            error: IncomingShareError.tooLarge,
          ),
        );
        expect(find.widgetWithText(WarnBox, l.importTooBig), findsOneWidget);
        expect(find.widgetWithText(FilledButton, l.importAddOne), findsNothing);
        expect(await tester.runAsync(() => rig.docs.loadAll()), isEmpty);
        await tapLabel(tester, l.importDone);
        await settleView(tester);

        final overLimit = Uint8List(importLimitBytes + 1);
        final header = '%PDF-1.4\n'.codeUnits;
        overLimit.setRange(0, header.length, header);
        await openSharedImport(
          tester,
          IncomingShare(fileName: 'over.pdf', bytes: overLimit),
        );
        expect(find.widgetWithText(WarnBox, l.importTooBig), findsOneWidget);
        expect(find.widgetWithText(FilledButton, l.importAddOne), findsNothing);
        expect(await tester.runAsync(() => rig.docs.loadAll()), isEmpty);
      },
    );

    testWidgets(
      '7. handles IncomingShareError.unreadable and empty/null bytes',
      (tester) async {
        await tester.runAsync(() => rig.unlock());
        final l = l10n();

        for (final share in [
          const IncomingShare(
            fileName: 'broken.pdf',
            error: IncomingShareError.unreadable,
          ),
          IncomingShare(fileName: 'empty.pdf', bytes: Uint8List(0)),
          const IncomingShare(fileName: 'null.pdf'),
        ]) {
          await openSharedImport(tester, share);
          expect(
            find.widgetWithText(WarnBox, l.sharedUnreadable),
            findsOneWidget,
            reason: share.fileName,
          );
          expect(find.widgetWithText(FilledButton, l.importAddOne), findsNothing);
          expect(await tester.runAsync(() => rig.docs.loadAll()), isEmpty);
          expect(await tester.runAsync(() => rig.vault.blobs.listIds()), isEmpty);
          await tapLabel(tester, l.importDone);
          await settleView(tester);
        }
      },
    );

    testWidgets(
      '8. vault locking mid-import shows notSavedLocked and leaves no partial document',
      (tester) async {
        late SecretKey dataKey;
        await tester.runAsync(() async {
          await rig.unlock();
          dataKey = rig.h.session.dataKey!;
        });
        await openSharedImport(
          tester,
          IncomingShare(fileName: 'receipt.pdf', bytes: _pdfBytes()),
        );

        final l = l10n();
        // Close importer (triggering ImportClosedException on importFiles).
        await tester.runAsync(() => rig.h.session.services!.importer.close());
        await tester.tap(find.widgetWithText(FilledButton, l.importAddOne));
        await tester.pump();
        await waitFor(
          tester,
          () => find.text(l.notSavedLocked).evaluate().isNotEmpty,
        );
        expect(find.widgetWithText(WarnBox, l.notSavedLocked), findsOneWidget);
        await tapLabel(tester, l.importDone);
        await settleView(tester);

        // Locking session directly while confirming also blocks saving with notSavedLocked.
        await openSharedImport(
          tester,
          IncomingShare(fileName: 'receipt2.pdf', bytes: _pdfBytes()),
        );
        rig.h.session.lock();
        await tester.tap(find.widgetWithText(FilledButton, l.importAddOne));
        await tester.pump();
        await waitFor(
          tester,
          () => find.text(l.notSavedLocked).evaluate().isNotEmpty,
        );
        await tapLabel(tester, l.importDone);
        await settleView(tester);

        // Opening SharedImportScreen when already locked pops cleanly.
        final popped = <bool>[];
        await openSharedImport(
          tester,
          IncomingShare(fileName: 'receipt3.pdf', bytes: _pdfBytes()),
          poppedLog: popped,
        );
        expect(popped, [true]);

        final stored = await tester.runAsync(() async {
          final vault = Vault.open(rig.h.root, dataKey, deviceId: 'check');
          return (
            await DocumentRepository(vault).loadAll(),
            await vault.blobs.listIds(),
          );
        });
        expect(stored!.$1, isEmpty);
        expect(stored.$2, isEmpty);
      },
    );

    testWidgets(
      'falls back to extraText metadata when PDF has no /Keywords and renders cleanly at 1.3x in tl',
      (tester) async {
        await tester.runAsync(() => rig.unlock());
        final l = l10n('tl');
        await openSharedImport(
          tester,
          IncomingShare(
            fileName: 'resibilis-fallback.pdf',
            bytes: _pdfBytes(),
            extraText:
                'Receipt\nsiloed:v1 {"source":"Resibilis Web","total":"1,200.00","category":"bill","date":"2026-11-20"}',
          ),
          lang: 'tl',
          textScale: 1.3,
        );

        expect(find.text(l.importConfirmOne), findsOneWidget);
        expect(find.text('resibilis-fallback.pdf'), findsOneWidget);
        expectLabelledAndBigEnough(tester);
        expect(tester.takeException(), isNull);

        await tester.tap(find.widgetWithText(FilledButton, l.importAddOne));
        await tester.pump();
        await waitFor(
          tester,
          () => find.byType(DetailsScreen).evaluate().isNotEmpty,
        );
        await waitFor(
          tester,
          () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
        );
        await settleView(tester);

        expect(
          tester.widget<TextField>(find.byType(TextField).first).controller!.text,
          'Resibilis Web',
        );
        expect(
          tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
          '1200.00',
        );
        expect(
          tester
              .widget<FilterChipButton>(
                find.widgetWithText(FilterChipButton, l.categoryBill),
              )
              .selected,
          isTrue,
        );
      },
    );
  });
}

class _ShareLauncher extends StatelessWidget {
  const _ShareLauncher({
    required this.session,
    required this.share,
    required this.onPopped,
  });

  final SessionController session;
  final IncomingShare share;
  final VoidCallback onPopped;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () async {
            await Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => SharedImportScreen(
                  session: session,
                  share: share,
                ),
              ),
            );
            onPopped();
          },
          child: const Text('open'),
        ),
      ),
    );
  }
}

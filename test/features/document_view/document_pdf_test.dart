// Task 18b: PDFs and other files in the document view. A PDF is drawn from the
// decrypted bytes in memory (never from a file), page by page.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dockeeper/core/vault/blob_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart' hide PdfException;
import 'package:pdfrx/pdfrx.dart' show PdfException, pdfrxFlutterInitialize;
import 'package:pdf/widgets.dart' as pw;

import 'package:dockeeper/features/document_view/page_pictures.dart';
import 'package:dockeeper/features/document_view/page_viewer.dart';

import '../ui_helpers.dart';
import 'document_support.dart';

/// Every file under [dirs], by path and size.
Map<String, int> snapshot(Iterable<Directory> dirs) {
  final out = <String, int>{};
  for (final d in dirs) {
    if (!d.existsSync()) continue;
    for (final e in d.listSync(recursive: true, followLinks: false)) {
      if (e is File) out[e.path] = e.lengthSync();
    }
  }
  return out;
}

Future<Uint8List> twoPagePdf() async {
  final font = pw.Font.ttf(
    ByteData.sublistView(
      File('assets/fonts/AtkinsonHyperlegible-Regular.ttf').readAsBytesSync(),
    ),
  );
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(base: font, bold: font),
  );
  doc.addPage(
    pw.Page(pageFormat: PdfPageFormat.a4, build: (_) => pw.Text('One')),
  );
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4.landscape,
      build: (_) => pw.Text('Two'),
    ),
  );
  return doc.save();
}

void main() {
  late DocRig rig;
  late Directory fakeTemp;

  setUpAll(() async {
    // pdfrx asks path_provider for the temp folder; there is no plugin on the host.
    fakeTemp = await Directory.systemTemp.createTemp('doc_pdf_temp');
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => fakeTemp.path,
        );
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    if (fakeTemp.existsSync()) await fakeTemp.delete(recursive: true);
  });

  setUp(() => rig = DocRig());
  tearDown(() => rig.dispose());

  // First in the file, on purpose: with the pdfrx worker already started from
  // inside a widget test, a plain test got no answer from it on this machine.
  test('a PDF that cannot be opened: the count and the drawing both fail, and it is not tried again', () async {
    await rig.unlock();
    await rig.addFileDoc(
      'p1',
      Uint8List.fromList([1, 2, 3, 4]),
      'application/pdf',
    );
    final doc = await rig.docs.get('p1');
    final blob = doc.pages.first.originalBlobId;
    final pictures = PagePictures(
      blobs: rig.vault.blobs,
      heic: FakeHeic(Uint8List(0)),
    );
    await expectLater(pictures.pdfPageCount(blob), throwsA(isA<PdfException>()));
    await expectLater(
      pictures.pdfPageCount(blob),
      throwsA(isA<StateError>()),
      reason: 'remembered',
    );
    await expectLater(
      pictures.renderPdfPage(blob, 0, full: false),
      throwsA(isA<StateError>()),
    );
    pictures.dispose();
  });

  testWidgets(
    'a two-page PDF opens from memory: both pages are drawn and no file is written',
    (tester) async {
      final pdf = await twoPagePdf();
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addFileDoc(
          'p1',
          pdf,
          'application/pdf',
          source: 'Statement',
          ocr: 'One\n\nTwo',
        );
      });
      final dirs = [rig.h.root, rig.h.session.cacheDir, fakeTemp];
      // pdfrx starts once per process; whatever that leaves behind is not the
      // view's doing, so start it first.
      await tester.runAsync(() async {
        await pdfrxFlutterInitialize();
      });
      final before = snapshot(dirs);

      await pumpDocument(tester, rig, 'p1');
      expect(
        find.text('Cleaned copy'),
        findsNothing,
        reason: 'a PDF has no cleaned copy',
      );
      expect(find.text('Adjust corners'), findsNothing);
      expect(find.text('Rotate'), findsNothing, reason: 'a PDF cannot be turned');
      await waitFor(tester, () => find.byType(RawImage).evaluate().isNotEmpty);
      expect(
        find.text('Page 1 of 2 · swipe for the next page'),
        findsOneWidget,
      );
      expect(find.byType(RawImage), findsOneWidget);
      final first = tester.widget<RawImage>(find.byType(RawImage)).image!;
      expect(first.width, lessThanOrEqualTo(2000));
      expect(first.height, 2000, reason: 'a portrait A4 page: long edge 2000');

      await tester.drag(find.byType(PageView), const Offset(-300, 0));
      await settleView(tester);
      await waitFor(tester, () {
        final images = tester
            .widgetList<RawImage>(find.byType(RawImage))
            .toList();
        return images.length == 1 && images.single.image!.width == 2000;
      });
      expect(find.text('Page 2 of 2'), findsOneWidget);
      final second = tester.widget<RawImage>(find.byType(RawImage)).image!;
      expect(second.width, 2000, reason: 'a landscape page: long edge 2000');

      // The full-screen view draws bigger, still from memory.
      await tester.tap(find.byType(PageView));
      await settleView(tester);
      await waitFor(tester, () {
        final images = tester.widgetList<RawImage>(find.byType(RawImage));
        return images.isNotEmpty && images.every((i) => i.image!.width == 3000);
      });
      await tester.tap(find.text('Close'));
      await settleView(tester);

      expect(snapshot(dirs), before, reason: 'no file was written anywhere');
      expect(
        find.text('One\n\nTwo'),
        findsOneWidget,
        reason: 'the words found',
      );
    },
  );

  testWidgets('a PDF page that cannot be drawn says so', (tester) async {
    final oldPrint = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = oldPrint);
    await tester.runAsync(() async {
      await rig.unlock();
      await rig.addFileDoc(
        'p1',
        Uint8List.fromList([1, 2, 3, 4]),
        'application/pdf',
      );
    });
    final doc = await tester.runAsync(() => rig.docs.get('p1'));
    await pumpScreen(
      tester,
      Scaffold(
        body: PageSlotView(
          pictures: _BrokenPictures(rig.vault.blobs),
          doc: doc!,
          slot: 0,
          original: false,
          boxWidth: 300,
        ),
      ),
    );
    await waitFor(
      tester,
      () => find.text('This PDF could not be shown.').evaluate().isNotEmpty,
    );
    expect(find.byType(RawImage), findsNothing);
  });

  testWidgets('another kind of file: a tile, no switch, no words', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await rig.unlock();
      await rig.addFileDoc(
        'f1',
        Uint8List.fromList([9, 9, 9, 9]),
        'text/plain',
        source: 'Notes',
      );
    });
    await pumpDocument(tester, rig, 'f1');
    await waitFor(tester, () => find.text('File').evaluate().isNotEmpty);
    expect(find.text('No preview'), findsOneWidget);
    expect(find.text('1 page'), findsOneWidget);
    expect(find.text('Cleaned copy'), findsNothing);
    expect(find.text('Adjust corners'), findsNothing);
    expect(find.text('Words found on it'), findsNothing);
    // The details and Move to trash are still there.
    expect(find.text('Added to the app'), findsOneWidget);
    expect(find.text('Move to trash'), findsOneWidget);
  });
}

/// Pictures whose PDF drawing always fails.
class _BrokenPictures extends PagePictures {
  _BrokenPictures(BlobStore blobs)
    : super(blobs: blobs, heic: FakeHeic(Uint8List(0)));

  @override
  Future<ui.Image> renderPdfPage(
    String blobId,
    int index, {
    required bool full,
  }) => Future.error(StateError('cannot draw'));
}

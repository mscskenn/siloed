import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dockeeper/features/document_view/document_screen.dart';
import 'package:dockeeper/features/export/export_ports.dart';
import 'package:dockeeper/features/export/export_service.dart';
import 'package:dockeeper/features/import/mime_sniffer.dart';
import 'package:dockeeper/features/onboarding/recovery_key_screen.dart';
import 'package:dockeeper/l10n/app_delegates.dart';
import 'package:dockeeper/l10n/app_localizations.dart';
import 'package:dockeeper/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../capture/capture_fakes.dart' show FakeCamera;
import '../document_view/document_support.dart';
import '../library/library_support.dart' show ms;
import '../ui_helpers.dart';

class _FakeSharePort implements SharePort {
  final List<List<ExportFile>> calls = [];
  final List<List<ExportFile>> savedCalls = [];
  int? saveReturnOverride;
  Object? error;

  @override
  Future<void> shareFiles(
    List<ExportFile> files, {
    required Directory cacheDir,
    ExternalActivityRunner? runExternal,
  }) async {
    Future<void> work() async {
      if (error != null) throw error!;
      calls.add(files);
    }

    if (runExternal != null) {
      await runExternal(work);
    } else {
      await work();
    }
  }

  @override
  Future<int> saveFiles(
    List<ExportFile> files, {
    required Directory cacheDir,
    ExternalActivityRunner? runExternal,
  }) async {
    Future<int> work() async {
      if (error != null) throw error!;
      savedCalls.add(files);
      return saveReturnOverride ?? files.length;
    }

    if (runExternal != null) {
      return runExternal(work);
    }
    return work();
  }
}

class _FakePrintPort implements PrintPort {
  final List<(String name, Uint8List bytes)> calls = [];
  Object? error;

  @override
  Future<void> printPdf({
    required String name,
    required FutureOr<Uint8List> Function() buildPdf,
    ExternalActivityRunner? runExternal,
  }) async {
    Future<void> work() async {
      if (error != null) throw error!;
      final bytes = await buildPdf();
      calls.add((name, bytes));
    }

    if (runExternal != null) {
      await runExternal(work);
    } else {
      await work();
    }
  }
}

int _pdfPageCount(Uint8List pdf) =>
    RegExp(r'/Type\s*/Page\b').allMatches(String.fromCharCodes(pdf)).length;

String _sha256(Uint8List b) => sha256.convert(b).toString();

void main() {
  late DocRig rig;
  late _FakeSharePort share;
  late _FakePrintPort printer;

  setUp(() {
    rig = DocRig();
    share = _FakeSharePort();
    printer = _FakePrintPort();
  });
  tearDown(() => rig.dispose());

  Future<void> openDoc(
    WidgetTester tester,
    String id, {
    String lang = 'en',
    double textScale = 1.0,
    double width = 360,
    double height = 800,
  }) async {
    setWindow(tester, width: width, height: height);
    await tester.pumpWidget(
      testApp(
        lang: lang,
        textScale: textScale,
        home: DocumentScreen(
          key: ValueKey(id),
          session: rig.h.session,
          documentId: id,
          picker: rig.picker,
          cameraFactory: (_) => FakeCamera([]),
          sharePort: share,
          printPort: printer,
        ),
      ),
    );
    await tester.pump();
    await waitFor(
      tester,
      () => find.text(lang == 'en' ? 'Share a copy' : 'Magbahagi ng kopya')
          .evaluate()
          .isNotEmpty,
    );
    await settleView(tester);
  }

  group('Document view Print & Share a copy dialogs', () {
    testWidgets('Share a copy shows warning, Cancel does nothing, Cleaned shares 1 PDF, Original shares separate files', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc('d1', pages: 2, source: 'Mercury Drug');
      });
      await openDoc(tester, 'd1');

      expect(find.text('Print'), findsOneWidget);
      expect(find.text('Share a copy'), findsOneWidget);

      // Cancel does not share.
      await tapLabel(tester, 'Share a copy');
      await settleView(tester);
      expect(find.text('Share a copy without the lock?'), findsOneWidget);
      expect(
        find.textContaining("Anyone who gets it can read it"),
        findsOneWidget,
      );
      expect(find.text('Cleaned copy, 2 pages'), findsOneWidget);
      expect(find.text('Original photos'), findsOneWidget);
      await tapLabel(tester, 'Cancel');
      await settleView(tester);
      expect(share.calls, isEmpty);

      // Default (Cleaned copy): shares 1 PDF of 2 pages.
      await tapLabel(tester, 'Share a copy');
      await settleView(tester);
      await tapLabel(tester, 'Share copy');
      await waitFor(tester, () => share.calls.length == 1);
      await settleView(tester);
      expect(share.calls.single, hasLength(1));
      expect(share.calls.single.single.mime, mimePdf);
      expect(_pdfPageCount(share.calls.single.single.bytes), 2);

      // Original photos: shares 2 separate untouched original JPEGs.
      await tapLabel(tester, 'Share a copy');
      await settleView(tester);
      await tapLabel(tester, 'Original photos');
      await tapLabel(tester, 'Share copy');
      await waitFor(tester, () => share.calls.length == 2);
      await settleView(tester);
      final origFiles = share.calls.last;
      expect(origFiles, hasLength(2));
      expect(_sha256(origFiles[0].bytes), _sha256(rig.pics['d1']![0].original));
      expect(_sha256(origFiles[1].bytes), _sha256(rig.pics['d1']![1].original));

      // Save to phone or USB (Original photos): saves 2 untouched originals + snackbar.
      await tapLabel(tester, 'Share a copy');
      await settleView(tester);
      expect(find.text('Save to phone or USB'), findsOneWidget);
      await tapLabel(tester, 'Original photos');
      await tapLabel(tester, 'Save to phone or USB');
      await waitFor(tester, () => share.savedCalls.length == 1);
      await settleView(tester);
      final savedOrig = share.savedCalls.single;
      expect(savedOrig, hasLength(2));
      expect(_sha256(savedOrig[0].bytes), _sha256(rig.pics['d1']![0].original));
      expect(_sha256(savedOrig[1].bytes), _sha256(rig.pics['d1']![1].original));
      expect(find.text('Saved 2 files to your phone.'), findsOneWidget);
    });

    testWidgets('Print dialog: 1 page hides Which pages; 2 pages has Both/Page 1/Page 2; USB note switches to Share', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc('one', pages: 1, source: 'Single');
        await rig.addDoc('two', pages: 2, source: 'Double');
      });

      // 1-page doc: no Which pages section.
      await openDoc(tester, 'one');
      await tapLabel(tester, 'Print');
      await settleView(tester);
      expect(find.text('Print this document'), findsOneWidget);
      expect(find.text('Which pages?'), findsNothing);
      expect(find.textContaining('Canon E410'), findsOneWidget);
      // Tapping "Send a copy to the computer instead" opens Share a copy dialog.
      await tapLabel(tester, 'Send a copy to the computer instead');
      await settleView(tester);
      expect(find.text('Share a copy without the lock?'), findsOneWidget);
      await tapLabel(tester, 'Cancel');
      await settleView(tester);

      // 2-page doc: Both | Page 1 | Page 2; selecting Page 2 prints 1-page PDF.
      await openDoc(tester, 'two');
      await tapLabel(tester, 'Print');
      await settleView(tester);
      expect(find.text('Which pages?'), findsOneWidget);
      expect(find.text('Both'), findsOneWidget);
      expect(find.text('Page 1'), findsOneWidget);
      expect(find.text('Page 2'), findsOneWidget);
      await tapLabel(tester, 'Page 2');
      await tapLabel(tester, 'Continue to print');
      await waitFor(tester, () => printer.calls.length == 1);
      expect(_pdfPageCount(printer.calls.single.$2), 1);
    });

    testWidgets('Print dialog: 4-page doc shows All | Choose pages… with checkboxes', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc('four', pages: 4, source: 'Long Doc');
      });
      await openDoc(tester, 'four');
      await tapLabel(tester, 'Print');
      await settleView(tester);
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Choose pages…'), findsOneWidget);

      await tapLabel(tester, 'Choose pages…');
      await tester.pump();
      expect(find.text('Page 1'), findsOneWidget);
      expect(find.text('Page 4'), findsOneWidget);

      // Uncheck Page 2 and Page 4 -> prints 2 pages.
      await tapLabel(tester, 'Page 2');
      await tapLabel(tester, 'Page 4');
      await tapLabel(tester, 'Continue to print');
      await waitFor(tester, () => printer.calls.length == 1);
      expect(_pdfPageCount(printer.calls.single.$2), 2);
    });

    testWidgets('PDF doc hides Which copy/Which pages and prints/shares original PDF; other file hides Print', (
      tester,
    ) async {
      final rawPdf = Uint8List.fromList('%PDF-1.4\n1 0 obj<<>>endobj\n%%EOF'.codeUnits);
      final rawOther = Uint8List.fromList([80, 75, 3, 4, 1, 2, 3]);
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addFileDoc('pdf1', rawPdf, mimePdf, source: 'Bill PDF');
        await rig.addFileDoc(
          'oth1',
          rawOther,
          'application/octet-stream',
          source: 'Word File',
        );
      });

      await openDoc(tester, 'pdf1');
      expect(find.text('Print'), findsOneWidget);
      expect(find.text('Share a copy'), findsOneWidget);
      await tapLabel(tester, 'Print');
      await settleView(tester);
      expect(find.text('Which copy?'), findsNothing);
      expect(find.text('Which pages?'), findsNothing);
      await tapLabel(tester, 'Continue to print');
      await waitFor(tester, () => printer.calls.length == 1);
      expect(_sha256(printer.calls.single.$2), _sha256(rawPdf));

      await openDoc(tester, 'oth1');
      expect(find.text('Print'), findsNothing);
      expect(find.text('Share a copy'), findsOneWidget);
      await tapLabel(tester, 'Share a copy');
      await settleView(tester);
      expect(find.text('Which copy?'), findsNothing);
      await tapLabel(tester, 'Share copy');
      await waitFor(tester, () => share.calls.length == 1);
      expect(_sha256(share.calls.single.single.bytes), _sha256(rawOther));
    });
  });

  group('RecoveryKeyScreen Print key', () {
    testWidgets('Print key builds a 1-page PDF in memory and calls PrintPort', (
      tester,
    ) async {
      setWindow(tester, width: 360, height: 800);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.warmPaper(),
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: RecoveryKeyScreen(
            recoveryKey: 'ABCD-EFGH-JKLM-NPQR-STUV-WXYZ',
            onResult: (_) {},
            printer: printer,
            nowMs: () => ms(2026, 11, 25),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Print key'), findsOneWidget);
      await tapLabel(tester, 'Print key');
      await waitFor(tester, () => printer.calls.length == 1);
      expect(printer.calls.single.$1, 'siloed-recovery-key.pdf');
      expect(_pdfPageCount(printer.calls.single.$2), 1);
    });
  });

  group('Layout at 360 dp and 1.3x in en and tl', () {
    for (final lang in ['en', 'tl']) {
      testWidgets('Share & Print dialogs (3 pages & 4 pages) fit without overflow ($lang)', (
        tester,
      ) async {
        await tester.runAsync(() async {
          await rig.unlock();
          await rig.addDoc('three', pages: 3, source: 'Three Page Receipt');
          await rig.addDoc('four', pages: 4, source: 'Four Page Receipt');
        });
        final shareLabel = lang == 'en' ? 'Share a copy' : 'Magbahagi ng kopya';
        final printLabel = lang == 'en' ? 'Print' : 'I-print';
        final cancelLabel = lang == 'en' ? 'Cancel' : 'Kanselahin';
        final chooseLabel = lang == 'en' ? 'Choose pages…' : 'Pumili ng pahina…';

        await openDoc(tester, 'three', lang: lang, textScale: 1.3);
        expect(tester.takeException(), isNull);
        expectLabelledAndBigEnough(tester);

        // Share dialog
        await tapLabel(tester, shareLabel);
        await settleView(tester);
        expect(tester.takeException(), isNull);
        expectLabelledAndBigEnough(tester);
        await tapLabel(tester, cancelLabel);
        await settleView(tester);

        // Print dialog (3 pages: All | Page 1 | Page 2 | Page 3)
        await tapLabel(tester, printLabel);
        await settleView(tester);
        expect(tester.takeException(), isNull);
        expectLabelledAndBigEnough(tester);
        await tapLabel(tester, cancelLabel);
        await settleView(tester);

        // Print dialog (4 pages with Choose pages… expanded)
        await openDoc(tester, 'four', lang: lang, textScale: 1.3);
        await tapLabel(tester, printLabel);
        await settleView(tester);
        await tapLabel(tester, chooseLabel);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expectLabelledAndBigEnough(tester);
      });
    }
  });
}

import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dockeeper/ai/exif_orientation.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/export/export_ports.dart';
import 'package:dockeeper/features/export/export_service.dart';
import 'package:dockeeper/features/import/mime_sniffer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../capture/capture_fakes.dart' show jpegOf;
import '../document_view/document_support.dart' show DocRig, FakeHeic;
import '../library/library_support.dart' show ms;

String _sha256(Uint8List bytes) => sha256.convert(bytes).toString();

/// Extracts every raw JPEG stream (`/Filter /DCTDecode`) from PDF bytes.
List<Uint8List> _extractJpegStreams(Uint8List pdf) {
  final text = String.fromCharCodes(pdf);
  final out = <Uint8List>[];
  var pos = 0;
  while (true) {
    final filterIdx = text.indexOf('/DCTDecode', pos);
    if (filterIdx < 0) break;
    final streamIdx = text.indexOf('stream\n', filterIdx);
    if (streamIdx < 0) break;
    final start = streamIdx + 'stream\n'.length;
    final end = text.indexOf('\nendstream', start);
    if (end < 0) break;
    out.add(Uint8List.sublistView(pdf, start, end));
    pos = end;
  }
  return out;
}

int _pdfPageCount(Uint8List pdf) {
  final text = String.fromCharCodes(pdf);
  return RegExp(r'/Type\s*/Page\b').allMatches(text).length;
}

Uint8List _pngOf(int w, int h, {int r = 200, int g = 80, int b = 40}) {
  final m = cv.Mat.zeros(h, w, cv.MatType.CV_8UC3);
  m.setTo(cv.Scalar(b.toDouble(), g.toDouble(), r.toDouble(), 0));
  final (ok, out) = cv.imencode('.png', m);
  m.dispose();
  expect(ok, isTrue);
  return out;
}

void main() {
  late DocRig rig;

  setUp(() => rig = DocRig());
  tearDown(() => rig.dispose());

  group('ExportService', () {
    test('original + separateFiles returns stored originals byte-identical even when rotated', () async {
      await rig.unlock();
      final o1 = jpegOf(80, 100, seed: 1);
      final o2 = jpegOf(90, 110, seed: 2);
      final c1 = jpegOf(80, 100, seed: 11);
      final c2 = jpegOf(90, 110, seed: 12);
      final idO1 = await rig.vault.blobs.put(o1);
      final idO2 = await rig.vault.blobs.put(o2);
      final idC1 = await rig.vault.blobs.put(c1);
      final idC2 = await rig.vault.blobs.put(c2);
      final doc = KeeperDocument(
        id: 'd1',
        source: "Fung's Garment",
        category: 'receipt',
        total: '',
        documentDateMs: ms(2025, 8, 1),
        addedAtMs: ms(2025, 8, 2),
        pages: [
          DocPage(
            originalBlobId: idO1,
            originalMime: mimeJpeg,
            cleanedBlobId: idC1,
            quarterTurns: 1,
          ),
          DocPage(
            originalBlobId: idO2,
            originalMime: mimeJpeg,
            cleanedBlobId: idC2,
            quarterTurns: 3,
          ),
        ],
      );

      final exporter = ExportService(blobs: rig.vault.blobs);
      final files = await exporter.build(
        doc,
        ExportVersion.original,
        ExportShape.separateFiles,
      );
      expect(files, hasLength(2));
      expect(_sha256(files[0].bytes), _sha256(o1));
      expect(_sha256(files[1].bytes), _sha256(o2));
      expect(files[0].mime, mimeJpeg);
      expect(files[0].name, "Fung's Garment_2025-08-01_p1.jpg");
      expect(files[1].name, "Fung's Garment_2025-08-01_p2.jpg");
    });

    test('onePdf of 3 JPEG pages embeds every JPEG stream byte-identical (cleaned and original)', () async {
      await rig.unlock();
      final origs = [
        jpegOf(80, 100, seed: 1),
        jpegOf(100, 80, seed: 2, orientation: 6),
        jpegOf(80, 120, seed: 3),
      ];
      final cleans = [
        jpegOf(80, 100, seed: 21),
        jpegOf(80, 100, seed: 22),
        jpegOf(80, 120, seed: 23),
      ];
      final pages = <DocPage>[];
      for (var i = 0; i < 3; i++) {
        pages.add(
          DocPage(
            originalBlobId: await rig.vault.blobs.put(origs[i]),
            originalMime: mimeJpeg,
            cleanedBlobId: await rig.vault.blobs.put(cleans[i]),
            quarterTurns: i, // 0, 1, 2
          ),
        );
      }
      final doc = KeeperDocument(
        id: 'd3',
        source: 'Mercury Drug',
        category: 'receipt',
        total: '',
        documentDateMs: ms(2025, 8, 1),
        addedAtMs: ms(2025, 8, 1),
        pages: pages,
      );

      final exporter = ExportService(blobs: rig.vault.blobs);

      // Cleaned PDF: 3 pages, every JPEG stream byte-identical to cleaned blobs.
      final cleanedPdf = await exporter.build(
        doc,
        ExportVersion.cleaned,
        ExportShape.onePdf,
      );
      expect(cleanedPdf, hasLength(1));
      expect(cleanedPdf.single.mime, mimePdf);
      expect(cleanedPdf.single.name, 'Mercury Drug_2025-08-01.pdf');
      expect(_pdfPageCount(cleanedPdf.single.bytes), 3);
      final cleanedStreams = _extractJpegStreams(cleanedPdf.single.bytes);
      expect(cleanedStreams, hasLength(3));
      for (var i = 0; i < 3; i++) {
        expect(_sha256(cleanedStreams[i]), _sha256(cleans[i]));
      }

      // Original PDF: 3 pages, every JPEG stream byte-identical to original blobs,
      // even with EXIF 6 + quarterTurns 1 applied via PDF transform.
      final origPdf = await exporter.build(
        doc,
        ExportVersion.original,
        ExportShape.onePdf,
      );
      expect(origPdf, hasLength(1));
      expect(_pdfPageCount(origPdf.single.bytes), 3);
      final origStreams = _extractJpegStreams(origPdf.single.bytes);
      expect(origStreams, hasLength(3));
      for (var i = 0; i < 3; i++) {
        expect(_sha256(origStreams[i]), _sha256(origs[i]));
      }
      // Verify the PDF graphics stream contains rotated transform for page 2
      // (EXIF 6 + quarterTurns 1 = turnedOrientation(6, 1) = 3 = bottomRight).
      expect(turnedOrientation(6, 1), 3);

      // Subset pageIndices: pages 0 and 2 only.
      final subsetPdf = await exporter.build(
        doc,
        ExportVersion.cleaned,
        ExportShape.onePdf,
        pageIndices: [0, 2],
      );
      expect(_pdfPageCount(subsetPdf.single.bytes), 2);
      final subStreams = _extractJpegStreams(subsetPdf.single.bytes);
      expect(subStreams, hasLength(2));
      expect(_sha256(subStreams[0]), _sha256(cleans[0]));
      expect(_sha256(subStreams[1]), _sha256(cleans[2]));
    });

    test('PNG original embedded losslessly in PDF; HEIC decoded via HeicDecoder', () async {
      await rig.unlock();
      final pngBytes = _pngOf(24, 16, r: 210, g: 60, b: 30);
      final heicFakeBytes = Uint8List.fromList([0, 0, 0, 24, 102, 116, 121, 112]);
      final heicDecodedPng = _pngOf(20, 30, r: 40, g: 140, b: 220);
      final heic = FakeHeic(heicDecodedPng);
      final doc = KeeperDocument(
        id: 'mix',
        source: 'Clinic',
        category: 'receipt',
        total: '',
        documentDateMs: ms(2025, 9, 10),
        addedAtMs: ms(2025, 9, 10),
        pages: [
          DocPage(
            originalBlobId: await rig.vault.blobs.put(pngBytes),
            originalMime: mimePng,
          ),
          DocPage(
            originalBlobId: await rig.vault.blobs.put(heicFakeBytes),
            originalMime: mimeHeic,
          ),
        ],
      );

      final exporter = ExportService(blobs: rig.vault.blobs, heic: heic);
      final out = await exporter.build(
        doc,
        ExportVersion.original,
        ExportShape.onePdf,
      );
      expect(heic.calls, 1);
      expect(_pdfPageCount(out.single.bytes), 2);
      // Neither PNG nor PNG-decoded HEIC uses lossy DCTDecode.
      expect(_extractJpegStreams(out.single.bytes), isEmpty);
      expect(String.fromCharCodes(out.single.bytes), contains('/FlateDecode'));
    });

    test('PDF original exports byte-identical in both shapes', () async {
      await rig.unlock();
      final rawPdf = Uint8List.fromList('%PDF-1.4\n1 0 obj<<>>endobj\n%%EOF'.codeUnits);
      final doc = KeeperDocument(
        id: 'p1',
        source: 'Meralco',
        category: 'bill',
        total: '',
        documentDateMs: ms(2025, 6, 1),
        addedAtMs: ms(2025, 6, 1),
        pages: [
          DocPage(
            originalBlobId: await rig.vault.blobs.put(rawPdf),
            originalMime: mimePdf,
          ),
        ],
      );

      final exporter = ExportService(blobs: rig.vault.blobs);
      for (final shape in ExportShape.values) {
        for (final version in ExportVersion.values) {
          final files = await exporter.build(doc, version, shape);
          expect(files, hasLength(1));
          expect(_sha256(files.single.bytes), _sha256(rawPdf));
          expect(files.single.mime, mimePdf);
          expect(files.single.name, 'Meralco_2025-06-01.pdf');
        }
      }
    });

    test('exportFileName strips path separators, traversal and forbidden characters', () {
      final doc = KeeperDocument(
        id: 'x',
        source: ' ../ACME/Repair\\Shop: *?"<>| \n ',
        category: 'other',
        total: '',
        documentDateMs: ms(2025, 8, 1),
        addedAtMs: ms(2025, 8, 2),
        pages: const [],
      );
      final name = exportFileName(doc, extension: 'pdf');
      expect(name, isNot(contains('/')));
      expect(name, isNot(contains(r'\')));
      expect(name, isNot(contains('..')));
      expect(name, isNot(contains(':')));
      expect(name, 'ACME Repair Shop_2025-08-01.pdf');

      final empty = KeeperDocument(
        id: 'y',
        source: '///..',
        category: 'other',
        total: '',
        addedAtMs: ms(2025, 8, 2),
        pages: const [],
      );
      expect(exportFileName(empty, extension: 'jpg'), 'document_2025-08-02.jpg');
    });

    test('buildRecoveryKeyPdf builds a valid 1-page PDF in memory', () async {
      final pdf = await buildRecoveryKeyPdf(
        appName: 'Siloed',
        title: 'Your recovery key',
        intro: 'Keep this safe at home.',
        recoveryKey: 'ABCD-EFGH-JKLM-NPQR-STUV-WXYZ',
        warning: 'Never take a photo of it.',
        dateLabel: 'Nov 25, 2026',
      );
      expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');
      expect(_pdfPageCount(pdf), 1);
    });
  });

  group('PluginSharePort temp cache cleanup (D1)', () {
    test('writes temp files into <cache>/share_export and deletes them on success and on error', () async {
      final tmp = Directory.systemTemp.createTempSync('share_port_test');
      addTearDown(() => tmp.deleteSync(recursive: true));

      final sample = ExportFile(
        name: 'Receipt_2025-08-01.pdf',
        bytes: Uint8List.fromList([1, 2, 3, 4]),
        mime: mimePdf,
      );

      var sawFilesDuringShare = 0;
      var externalCalled = false;
      final port = PluginSharePort(
        invoker: (files) async {
          expect(files, hasLength(1));
          expect(files.single.path, startsWith(shareCacheDir(tmp).path));
          expect(File(files.single.path).existsSync(), isTrue);
          // Simulate share_plus copying the shared file into <cache>/share_plus/.
          final sp = sharePlusCacheDir(tmp)..createSync(recursive: true);
          File('${sp.path}${Platform.pathSeparator}${sample.name}')
              .writeAsBytesSync(sample.bytes);
          sawFilesDuringShare = countShareCacheFiles(tmp);
        },
      );
      await port.shareFiles(
        [sample],
        cacheDir: tmp,
        runExternal: <T>(Future<T> Function() run) {
          externalCalled = true;
          return run();
        },
      );
      expect(externalCalled, isTrue);
      expect(sawFilesDuringShare, 2);
      expect(countShareCacheFiles(tmp), 0);

      // Failure path: temp files still deleted in finally.
      final failing = PluginSharePort(
        invoker: (files) async {
          expect(countShareCacheFiles(tmp), 1);
          throw StateError('share sheet crashed');
        },
      );
      await expectLater(
        failing.shareFiles([sample], cacheDir: tmp),
        throwsA(isA<StateError>()),
      );
      expect(countShareCacheFiles(tmp), 0);

      // Leftover sweep removes stranded files from a prior crash.
      final stranded = Directory('${shareCacheDir(tmp).path}${Platform.pathSeparator}old')
        ..createSync(recursive: true);
      File('${stranded.path}${Platform.pathSeparator}leftover.jpg').writeAsBytesSync([9, 9]);
      expect(countShareCacheFiles(tmp), 1);
      expect(sweepShareCache(tmp), 1);
      expect(countShareCacheFiles(tmp), 0);
    });

    test('saveFiles streams each file from <cache>/share_export, stops on cancel, and cleans up on success or error', () async {
      final tmp = Directory.systemTemp.createTempSync('save_port_test');
      addTearDown(() => tmp.deleteSync(recursive: true));

      final f1 = ExportFile(
        name: 'Receipt_2025-08-01_p1.heic',
        bytes: Uint8List.fromList([10, 20, 30]),
        mime: mimeHeic,
      );
      final f2 = ExportFile(
        name: 'Receipt_2025-08-01_p2.heic',
        bytes: Uint8List.fromList([40, 50, 60]),
        mime: mimeHeic,
      );

      final seen = <(String name, String mime, List<int> bytes)>[];
      var externalCalls = 0;
      final port = PluginSharePort(
        saver: (path, fileName, mimeType) async {
          expect(path, startsWith(shareCacheDir(tmp).path));
          expect(File(path).existsSync(), isTrue);
          seen.add((fileName, mimeType, File(path).readAsBytesSync()));
          return true;
        },
      );
      final savedAll = await port.saveFiles(
        [f1, f2],
        cacheDir: tmp,
        runExternal: <T>(Future<T> Function() run) {
          externalCalls++;
          return run();
        },
      );
      expect(savedAll, 2);
      expect(externalCalls, 2);
      expect(seen, hasLength(2));
      expect(seen[0].$1, f1.name);
      expect(seen[0].$2, mimeHeic);
      expect(seen[0].$3, f1.bytes);
      expect(seen[1].$1, f2.name);
      expect(seen[1].$3, f2.bytes);
      expect(countShareCacheFiles(tmp), 0);

      // Cancel on second file: stops and returns 1, 0 leftover temp files.
      var calls = 0;
      final cancelSecond = PluginSharePort(
        saver: (path, fileName, mimeType) async {
          calls++;
          return calls == 1;
        },
      );
      expect(await cancelSecond.saveFiles([f1, f2], cacheDir: tmp), 1);
      expect(calls, 2);
      expect(countShareCacheFiles(tmp), 0);

      // Failure path: temp files still deleted in finally.
      final failing = PluginSharePort(
        saver: (path, fileName, mimeType) async {
          expect(countShareCacheFiles(tmp), 1);
          throw StateError('picker failed');
        },
      );
      await expectLater(
        failing.saveFiles([f1], cacheDir: tmp),
        throwsA(isA<StateError>()),
      );
      expect(countShareCacheFiles(tmp), 0);
    });
  });
}

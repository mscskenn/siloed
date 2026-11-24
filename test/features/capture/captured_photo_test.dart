// Task 16 (ruling 13): the upright preview and the two frames.
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:dockeeper/ai/cleanup_engine.dart' show CleanupEngine, Corners, GlobalAdjust, UnsupportedImageException;
import 'package:dockeeper/ai/processing_queue.dart' show isConvexQuadInOrder;
import 'package:dockeeper/ai/exif_orientation.dart' as exif;
import 'package:dockeeper/features/capture/captured_photo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../../ai/exif_test_helper.dart';

/// A [w]x[h] JPEG whose LEFT half is red and RIGHT half is blue (BGR).
Uint8List halvesJpeg(int w, int h) {
  final m = cv.Mat.zeros(h, w, cv.MatType.CV_8UC3);
  cv.rectangle(m, cv.Rect(0, 0, w ~/ 2, h), cv.Scalar(0, 0, 255, 0), thickness: -1);
  cv.rectangle(m, cv.Rect(w ~/ 2, 0, w - w ~/ 2, h), cv.Scalar(255, 0, 0, 0), thickness: -1);
  final (ok, out) = cv.imencode('.jpg', m);
  m.dispose();
  expect(ok, isTrue);
  return out;
}

/// (cols, rows, BGR of the centre of the top half, BGR of the centre of the
/// left half) of a decoded JPEG, EXIF ignored.
(int, int, List<int>, List<int>) probe(Uint8List jpg) {
  final m = cv.imdecode(jpg, cv.IMREAD_COLOR | cv.IMREAD_IGNORE_ORIENTATION);
  List<int> px(int x, int y) {
    final v = m.at<cv.Vec3b>(y, x);
    return [v.val1, v.val2, v.val3];
  }

  final r = (m.cols, m.rows, px(m.cols ~/ 2, m.rows ~/ 4), px(m.cols ~/ 4, m.rows ~/ 2));
  m.dispose();
  return r;
}

bool isRed(List<int> bgr) => bgr[2] > 200 && bgr[0] < 60;
bool isBlue(List<int> bgr) => bgr[0] > 200 && bgr[2] < 60;

void main() {
  test('no EXIF: the preview is the photo, the frames are the same', () async {
    final bytes = halvesJpeg(80, 60);
    final p = await CapturedPhoto.open(bytes);
    expect((p.storedWidth, p.storedHeight, p.orientation), (80, 60, 1));
    expect(p.displaySize, const Size(80, 60));
    final (w, h, _, left) = probe(p.preview);
    expect((w, h), (80, 60));
    expect(isRed(left), isTrue);
    expect(p.bytes, same(bytes));
  });

  test('orientation 6: the preview is upright, corners map between the frames', () async {
    // Stored 80x60, red on the left. Rotated 90 clockwise to be upright, the
    // red half is on TOP and the photo is 60x80.
    final bytes = withOrientation(halvesJpeg(80, 60), 6);
    final p = await CapturedPhoto.open(bytes);
    expect((p.storedWidth, p.storedHeight, p.orientation), (80, 60, 6));
    expect(p.displaySize, const Size(60, 80));
    final (w, h, top, _) = probe(p.preview);
    expect((w, h), (60, 80));
    expect(isRed(top), isTrue, reason: 'red half is on top once upright');

    // The whole photo in both frames.
    final upright = p.fullFrameUpright;
    expect(upright, [0, 0, 60, 0, 60, 80, 0, 80]);
    final stored = p.uprightToStored(upright);
    expect(isConvexQuadInOrder(stored), isTrue);
    expect(stored, [0, 0, 80, 0, 80, 60, 0, 60]);
    expect(p.storedToUpright(stored), upright);
    expect(p.uprightToNormalizedStored(upright), [0, 0, 1, 0, 1, 1, 0, 1]);
    expect(p.uprightToStoredCorners(upright).xy, stored);
  });

  test('a large photo gets a preview of at most 1400 px; the bytes stay', () async {
    final bytes = halvesJpeg(3000, 2000);
    final p = await CapturedPhoto.open(bytes);
    final (w, h, _, _) = probe(p.preview);
    expect((w, h), (1400, 933));
    expect(p.storedWidth, 3000);
    expect(p.bytes.length, bytes.length);
  });

  test('something that is not a JPEG or PNG is refused', () async {
    await expectLater(
      CapturedPhoto.open(Uint8List.fromList(List.filled(100, 1))),
      throwsA(isA<UnsupportedImageException>()),
    );
    // A JPEG header with no picture behind it.
    final truncated = halvesJpeg(80, 60).sublist(0, 120);
    await expectLater(
      CapturedPhoto.open(truncated),
      throwsA(isA<UnsupportedImageException>()),
    );
  });

  test('the preview is turned upright by the same step as the cleanup engine', () async {
    for (final o in [3, 6, 8]) {
      final bytes = withOrientation(halvesJpeg(80, 60), o);
      final p = await CapturedPhoto.open(bytes);
      final (pw, ph, _, _) = probe(p.preview);
      expect(Size(pw.toDouble(), ph.toDouble()), p.displaySize, reason: 'size, orientation $o');
      final cleaned = await CleanupEngine().clean(
        bytes,
        Corners.fullFrame(80, 60),
        adjust: GlobalAdjust.off,
      );
      final a = cv.imdecode(p.preview, cv.IMREAD_COLOR | cv.IMREAD_IGNORE_ORIENTATION);
      final b = cv.imdecode(cleaned, cv.IMREAD_COLOR | cv.IMREAD_IGNORE_ORIENTATION);
      expect((a.cols, a.rows), (b.cols, b.rows));
      final diff = cv.absDiff(a, b);
      final mean = cv.mean(diff).val1 + cv.mean(diff).val2 + cv.mean(diff).val3;
      a.dispose();
      b.dispose();
      diff.dispose();
      expect(mean / 3, lessThan(6), reason: 'pixels match the cleanup rotation, orientation $o');
    }
  });

  group('uprightPreview (Task 18b ruling 18)', () {
    test('turns the photo upright and has no orientation tag of its own', () async {
      final bytes = withOrientation(halvesJpeg(80, 60), 6);
      final out = await uprightPreview(bytes);
      final (w, h, _, _) = probe(out);
      expect((w, h), (60, 80), reason: 'a quarter turn swaps the sides');
      expect(exif.readExifOrientation(out), 1, reason: 'no orientation tag is left');
    });

    test('the long side is at most longEdge (default 1400)', () async {
      final big = halvesJpeg(1600, 800);
      final (w, h, _, _) = probe(await uprightPreview(big));
      expect((w, h), (1400, 700));
      final (w2, h2, _, _) = probe(await uprightPreview(big, longEdge: 400));
      expect((w2, h2), (400, 200));
      final (w3, h3, _, _) = probe(await uprightPreview(halvesJpeg(80, 60), longEdge: 4096));
      expect((w3, h3), (80, 60), reason: 'never made bigger');
    });

    test('the stored bytes are not touched', () async {
      final bytes = withOrientation(halvesJpeg(80, 60), 3);
      final copy = Uint8List.fromList(bytes);
      await uprightPreview(bytes);
      expect(bytes, copy);
    });

    test('bytes that are not an image: UnsupportedImageException', () async {
      await expectLater(
        uprightPreview(Uint8List.fromList([1, 2, 3, 4])),
        throwsA(isA<UnsupportedImageException>()),
      );
    });
  });
}

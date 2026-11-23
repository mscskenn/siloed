// Shared fakes for the Task 16 tests: a camera that hands out given JPEGs, an
// edge detector with a settable answer, and real (tiny) JPEG makers.
import 'dart:async';
import 'dart:typed_data';

import 'package:dockeeper/ai/cleanup_engine.dart';
import 'package:dockeeper/ai/edge_detector.dart';
import 'package:dockeeper/features/capture/camera_port.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../../ai/exif_test_helper.dart';

/// A real [w]x[h] JPEG. [seed] moves a dark block, so different seeds give
/// different bytes.
Uint8List jpegOf(int w, int h, {int seed = 0, int? orientation}) {
  final m = cv.Mat.zeros(h, w, cv.MatType.CV_8UC3);
  m.setTo(cv.Scalar(235, 240, 245, 0));
  final x = 5 + (seed * 7) % (w ~/ 2);
  cv.rectangle(m, cv.Rect(x, 10, w ~/ 4, h ~/ 4), cv.Scalar(40, 40, 40, 0), thickness: -1);
  final (ok, out) = cv.imencode('.jpg', m);
  m.dispose();
  expect(ok, isTrue);
  return orientation == null ? out : withOrientation(out, orientation);
}

/// A camera that returns the queued photos one by one.
class FakeCamera implements CameraPort {
  FakeCamera(this.shots);

  /// Photos still to be handed out.
  final List<Uint8List> shots;

  /// When set, [open] fails with it.
  CameraProblem? openError;

  /// When set, [takePicture] waits for it (a slow shot).
  Completer<void>? shotGate;

  /// When set, [takePicture] fails with it.
  CameraProblem? shotError;

  int opened = 0, taken = 0, disposed = 0;

  @override
  Future<void> open() async {
    opened++;
    final e = openError;
    if (e != null) throw e;
  }

  @override
  Widget buildPreview(BuildContext context) => const SizedBox(
    key: ValueKey('fake-preview'),
    width: 200,
    height: 300,
  );

  @override
  Future<Uint8List> takePicture() async {
    taken++;
    await shotGate?.future;
    final e = shotError;
    if (e != null) throw e;
    return shots.removeAt(0);
  }

  @override
  Future<void> dispose() async => disposed++;
}

/// Answers every call with [result] (a settable function of the bytes).
class FakeEdgeDetector implements EdgeDetector {
  /// Stored-frame corners to return; by default a slightly inset quad of a
  /// photo of the given size.
  EdgeDetection Function(Uint8List bytes) result = (_) => EdgeDetection(
    Corners([10, 10, 110, 12, 108, 150, 12, 148]),
    0.9,
    false,
  );

  Object? throwWith;
  int calls = 0, disposed = 0;
  final seen = <Uint8List>[];

  @override
  Future<EdgeDetection> detect(Uint8List imageBytes) async {
    calls++;
    seen.add(imageBytes);
    final t = throwWith;
    if (t != null) throw t;
    return result(imageBytes);
  }

  @override
  Future<void> dispose() async => disposed++;
}

// Task 12: on-device document edge detection (AI 1).
//
// DocAligner (DocsaidLab, Apache-2.0) heatmap model through ONNX Runtime, CPU.
// Contract: docs/spike-results.md section 4.
//   decode (stored frame, EXIF ignored, BGR) -> 256x256 INTER_LINEAR (aspect not
//   kept) -> CHW float32 / 255 -> model `img` [1,3,256,256] -> `heatmap` [1,4,128,128]
//   -> pure-Dart post-processing (docaligner_post.dart) -> 4 corners TL,TR,BR,BL.
// Fewer than 4 corners, or confidence below [edgeConfidenceThreshold], gives the
// full frame with usedFallback true (Task 14 shows the "Check corners" badge).
//
// Threads: decode/resize and post-processing run in short-lived isolates
// (Isolate.run). The ONNX call goes from the root isolate: the plugin handles
// its method channel on its own background task queue
// (flutter_onnxruntime-1.9.0 FlutterOnnxruntimePlugin.kt:169-176), so the UI
// isolate only awaits and the Android main thread is not used for inference.
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

import 'cleanup_engine.dart' show Corners, UnsupportedImageException;
import 'docaligner_post.dart';

/// Below this the page is not trusted and the full frame is returned.
/// Chosen in Task 1 (17/21 with zero crops cutting into the paper).
const edgeConfidenceThreshold = 0.70;

const edgeModelAsset = 'assets/models/fastvit_sa24_h_e_bifpn_256_fp32.onnx';
const edgeModelInputSize = 256;
const edgeHeatmapSize = 128;
const edgeHeatmapChannels = 4;

class EdgeDetection {
  const EdgeDetection(this.corners, this.confidence, this.usedFallback);

  /// Source pixels of the stored frame, TL, TR, BR, BL.
  final Corners corners;

  /// 0..1: the weakest corner's heatmap peak.
  final double confidence;

  /// True when [corners] is the full frame because nothing trustworthy was found.
  final bool usedFallback;
}

abstract class EdgeDetector {
  /// Finds the page corners in [imageBytes].
  ///
  /// Throws ONLY [UnsupportedImageException] (the image itself cannot be decoded).
  /// Every model-side failure (session creation, inference, a wrong-shaped or
  /// non-finite output) returns the full frame with usedFallback true and
  /// confidence 0.0, and is reported locally with debugPrint.
  Future<EdgeDetection> detect(Uint8List imageBytes);

  /// Releases the model session (about 83 MB). Safe to call more than once.
  Future<void> dispose();
}

/// The model part only, so tests can swap in a fake. [run] takes the
/// [1,3,256,256] float32 tensor and returns the flattened [1,4,128,128] heatmap.
abstract class HeatmapModel {
  Future<Float32List> run(Float32List input);
  Future<void> dispose();
}

class ModelInput {
  ModelInput(this.tensor, this.width, this.height);
  final Float32List tensor;

  /// Size of the decoded image (stored frame).
  final int width, height;
}

/// Decode and resize for the model. Throws [UnsupportedImageException] when
/// OpenCV cannot decode [bytes]. Top level so it can run in an isolate.
ModelInput preprocessForModel(Uint8List bytes) {
  final bgr = cv.imdecode(bytes, cv.IMREAD_COLOR | cv.IMREAD_IGNORE_ORIENTATION);
  if (bgr.isEmpty) {
    bgr.dispose();
    throw const UnsupportedImageException('The image could not be decoded.');
  }
  final w = bgr.cols, h = bgr.rows;
  cv.Mat? small;
  try {
    small = cv.resize(bgr, (edgeModelInputSize, edgeModelInputSize), interpolation: cv.INTER_LINEAR);
    final px = small.data; // BGR, HWC
    const plane = edgeModelInputSize * edgeModelInputSize;
    final t = Float32List(3 * plane);
    for (var p = 0; p < plane; p++) {
      for (var c = 0; c < 3; c++) {
        t[c * plane + p] = px[3 * p + c] / 255.0;
      }
    }
    return ModelInput(t, w, h);
  } finally {
    bgr.dispose();
    small?.dispose();
  }
}

/// Heatmap -> [EdgeDetection] in source pixels. Channels 0..3 are TL, TR, BR, BL.
/// Fewer than 4 corners, or confidence below [threshold], gives the full frame
/// (the confidence is still reported). A NaN or infinite value
/// in the heatmap gives the full frame with confidence 0.
EdgeDetection detectionFromHeatmap(Float32List heatmap, int srcW, int srcH,
    {double threshold = edgeConfidenceThreshold}) {
  if (!heatmap.every((v) => v.isFinite)) {
    debugPrint('The edge model returned a non-finite value, using the full frame.');
    return EdgeDetection(Corners.fullFrame(srcW, srcH), 0.0, true);
  }
  final r = heatmapToCorners(heatmap, edgeHeatmapSize, edgeHeatmapSize, srcW, srcH);
  final conf = r.peaks.reduce(math.min).clamp(0.0, 1.0).toDouble();
  final found = r.points.where((p) => p != null).length;
  if (found < 4 || conf < threshold) {
    return EdgeDetection(Corners.fullFrame(srcW, srcH), conf, true);
  }
  return EdgeDetection(Corners([for (final p in r.points) ...p!]), conf, false);
}

class DocAlignerEdgeDetector implements EdgeDetector {
  /// [model] defaults to the ONNX Runtime session on the bundled model.
  DocAlignerEdgeDetector({HeatmapModel? model, this.threshold = edgeConfidenceThreshold})
      : _model = model ?? OnnxHeatmapModel();

  final HeatmapModel _model;
  final double threshold;

  @override
  Future<EdgeDetection> detect(Uint8List imageBytes) async {
    // The only failure that reaches the caller: the image itself cannot be decoded.
    final input = await Isolate.run(() => preprocessForModel(imageBytes));
    final w = input.width, h = input.height, t = threshold;
    try {
      final heatmap = await _model.run(input.tensor);
      const expected = edgeHeatmapChannels * edgeHeatmapSize * edgeHeatmapSize;
      if (heatmap.length != expected) {
        throw StateError('The edge model returned ${heatmap.length} values, expected $expected.');
      }
      // Plain values cross the isolate boundary, not Corners.
      final (xy, conf, fallback) = await Isolate.run(() {
        final d = detectionFromHeatmap(heatmap, w, h, threshold: t);
        return (d.corners.xy.toList(), d.confidence, d.usedFallback);
      });
      return EdgeDetection(Corners(xy), conf, fallback);
    } catch (e, st) {
      // Local report only: no telemetry, no files.
      debugPrint('Edge detection failed, using the full frame: $e\n$st');
      return EdgeDetection(Corners.fullFrame(w, h), 0.0, true);
    }
  }

  @override
  Future<void> dispose() => _model.dispose();
}

/// A value opened on first use and reused. A failed open is NOT kept: the next
/// [get] tries again. [close] never throws.
class LazyResource<T> {
  LazyResource(this._open, this._close);
  final Future<T> Function() _open;
  final Future<void> Function(T) _close;
  T? _value;
  Future<T>? _opening;

  Future<T> get() {
    final v = _value;
    if (v != null) return Future.value(v);
    return _opening ??= _open().then((r) {
      _value = r;
      return r;
    }, onError: (Object e, StackTrace st) {
      _opening = null;
      Error.throwWithStackTrace(e, st);
    });
  }

  Future<void> close() async {
    final pending = _opening;
    _opening = null;
    T? v = _value;
    _value = null;
    if (v == null && pending != null) {
      try {
        v = await pending;
      } catch (_) {
        v = null;
      }
      _value = null;
    }
    if (v != null) {
      try {
        await _close(v);
      } catch (e) {
        debugPrint('Closing the edge model failed: $e');
      }
    }
  }
}

/// ONNX Runtime (CPU, 4 intra-op threads as measured in the spike). The session
/// is created on the first [run] and reused; [dispose] closes it.
class OnnxHeatmapModel implements HeatmapModel {
  OnnxHeatmapModel()
      : _session = LazyResource<OrtSession>(
            () => OnnxRuntime().createSessionFromAsset(edgeModelAsset,
                options: OrtSessionOptions(providers: [OrtProvider.CPU], intraOpNumThreads: 4)),
            (s) => s.close());

  final LazyResource<OrtSession> _session;

  /// Opens the session now (used by the device test to time it on its own).
  Future<void> warmUp() async {
    await _session.get();
  }

  @override
  Future<Float32List> run(Float32List input) async {
    final session = await _session.get();
    final inVal = await OrtValue.fromList(input, [1, 3, edgeModelInputSize, edgeModelInputSize]);
    Map<String, OrtValue>? outs;
    try {
      outs = await session.run({'img': inVal});
      final hm = outs['heatmap'] ?? outs.values.first;
      const want = [1, edgeHeatmapChannels, edgeHeatmapSize, edgeHeatmapSize];
      final shape = hm.shape;
      if (shape.length != want.length || !Iterable<int>.generate(want.length).every((i) => shape[i] == want[i])) {
        throw StateError('The edge model output has shape $shape, expected $want.');
      }
      final flat = await hm.asFlattenedList();
      final out = Float32List(flat.length);
      for (var i = 0; i < out.length; i++) {
        out[i] = (flat[i] as num).toDouble();
      }
      return out;
    } finally {
      await inVal.dispose();
      for (final v in outs?.values ?? const <OrtValue>[]) {
        await v.dispose();
      }
    }
  }

  @override
  Future<void> dispose() => _session.close();
}

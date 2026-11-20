// Task 1C: document-edge model evaluation on the phone (round 1 M-LSD tiny,
// round 2 u2netp, round 3 DocAligner).
//
// Needs (pushed with tool/edge_device.sh, never in assets or git):
//   files/models/*.tflite, files/models/*.onnx, files/fixtures/*.jpg, files/ids/*.jpg
// Writes files/edge_results/<variant>.json (pulled into private/edge_results).
//
// Pre-processing follows navervision/mlsd utils.py pred_squares():
//   RGB image -> cv2.resize(INTER_AREA) to input x input -> append a channel of
//   ones (RGBA) -> float32, values 0..255 (no normalisation) -> [1, S, S, 4].
// Post-processing: package:edge_eval (pure-Dart port of pred_squares).
// Times: decode is reported apart; resize + inference + post = total.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartcv4/dartcv.dart' as cv;
import 'package:dockeeper_spike/spike_util.dart';
import 'package:edge_eval/edge_eval.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

Map<String, Object?> tensorInfo(Tensor t) => {'name': t.name, 'shape': t.shape, 'type': t.type.toString()};

/// Copies an int32/int64 tensor into Dart ints.
List<int> readInts(Tensor t) {
  final d = t.data;
  final n = t.numElements();
  if (t.type == TensorType.int64) return d.buffer.asInt64List(d.offsetInBytes, n).toList();
  if (t.type == TensorType.int32) return d.buffer.asInt32List(d.offsetInBytes, n).toList();
  if (t.type == TensorType.float32) return d.buffer.asFloat32List(d.offsetInBytes, n).map((v) => v.round()).toList();
  throw StateError('points tensor type ${t.type}');
}

/// Copies a float32 tensor.
Float32List readFloats(Tensor t) {
  final d = t.data;
  if (t.type != TensorType.float32) throw StateError('float tensor type ${t.type}');
  return Float32List.fromList(d.buffer.asFloat32List(d.offsetInBytes, t.numElements()));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('1C: M-LSD tiny edge detection on fixtures', (tester) async {
    final files = await getApplicationSupportDirectory();
    final models = Directory('${files.path}/models').listSync().whereType<File>().where((f) => f.path.endsWith('.tflite')).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    final images = <File>[
      ...Directory('${files.path}/fixtures').listSync().whereType<File>(),
      ...Directory('${files.path}/ids').listSync().whereType<File>(),
    ]..sort((a, b) => a.path.compareTo(b.path));
    dk('EDGE models=${models.length} images=${images.length}');
    expect(models, isNotEmpty);
    final outDir = Directory('${files.path}/edge_results')..createSync(recursive: true);

    for (final mf in models) {
      final variant = mf.uri.pathSegments.last.replaceAll('.tflite', '');
      final result = <String, Object?>{'variant': variant, 'modelBytes': mf.lengthSync()};
      Interpreter interp;
      try {
        interp = Interpreter.fromFile(mf, options: InterpreterOptions()..threads = 4);
        interp.allocateTensors();
      } catch (e) {
        dk('EDGE $variant LOAD FAIL: $e');
        result['error'] = 'load: $e';
        File('${outDir.path}/$variant.json').writeAsStringSync(jsonEncode(result));
        continue;
      }
      final ins = interp.getInputTensors(), outs = interp.getOutputTensors();
      result['inputs'] = ins.map(tensorInfo).toList();
      result['outputs'] = outs.map(tensorInfo).toList();
      dk('EDGE $variant inputs=${result['inputs']}');
      dk('EDGE $variant outputs=${result['outputs']}');

      final inShape = ins[0].shape; // expected [1, S, S, 4]
      final size = inShape[1];
      // Identify outputs by shape, not by position (do not assume the order).
      int? ptsIdx, scoreIdx, vmapIdx;
      for (var k = 0; k < outs.length; k++) {
        final s = outs[k].shape;
        if (s.length == 4 && s[3] == 4) {
          vmapIdx = k;
        } else if (s.length == 3 && s[2] == 2) {
          ptsIdx = k;
        } else if (s.length == 2) {
          scoreIdx = k;
        }
      }
      result['outputRoles'] = {'pts': ptsIdx, 'scores': scoreIdx, 'vmap': vmapIdx};
      if (ptsIdx == null || scoreIdx == null || vmapIdx == null || inShape.length != 4 || inShape[3] != 4) {
        result['error'] = 'unexpected tensor layout';
        dk('EDGE $variant unexpected tensor layout');
        File('${outDir.path}/$variant.json').writeAsStringSync(jsonEncode(result));
        interp.close();
        continue;
      }
      final mapH = outs[vmapIdx].shape[1], mapW = outs[vmapIdx].shape[2];

      final perImage = <Map<String, Object?>>[];
      var warm = true;
      for (final imf in [images.first, ...images]) {
        final name = imf.uri.pathSegments.last;
        final group = imf.parent.uri.pathSegments.where((s) => s.isNotEmpty).last;
        final bytes = imf.readAsBytesSync();
        final sw = Stopwatch()..start();
        final bgr = cv.imdecode(bytes, cv.IMREAD_COLOR | cv.IMREAD_IGNORE_ORIENTATION);
        final tDecode = sw.elapsedMicroseconds;
        final srcW = bgr.cols, srcH = bgr.rows;

        sw.reset();
        final rgb = cv.cvtColor(bgr, cv.COLOR_BGR2RGB);
        final small = cv.resize(rgb, (size, size), interpolation: cv.INTER_AREA);
        final px = small.data; // continuous, S*S*3
        final input = Float32List(size * size * 4);
        for (var p = 0, q = 0; p < size * size; p++) {
          input[q++] = px[3 * p].toDouble();
          input[q++] = px[3 * p + 1].toDouble();
          input[q++] = px[3 * p + 2].toDouble();
          input[q++] = 1.0;
        }
        final tResize = sw.elapsedMicroseconds;
        bgr.dispose();
        rgb.dispose();
        small.dispose();

        String? err;
        sw.reset();
        try {
          ins[0].data = input.buffer.asUint8List();
          interp.invoke();
        } catch (e) {
          err = 'invoke: $e';
        }
        final tInfer = sw.elapsedMicroseconds;
        if (err != null) {
          dk('EDGE $variant $name INVOKE FAIL: $err');
          if (!warm) perImage.add({'file': name, 'group': group, 'error': err});
          warm = false;
          continue;
        }

        sw.reset();
        final outs2 = interp.getOutputTensors();
        final ptsRaw = readInts(outs2[ptsIdx]);
        final scRaw = readFloats(outs2[scoreIdx]);
        final vmap = readFloats(outs2[vmapIdx]);
        final segs = decodeSegments(
            ptsYX: ptsRaw, scores: scRaw, vmap: vmap, mapW: mapW, mapH: mapH, scoreThr: MlsdParams.demo.score);
        final det = detectQuad(segs,
            inputSize: size,
            srcW: srcW.toDouble(),
            srcH: srcH.toDouble(),
            params: MlsdParams.demo,
            confidenceThreshold: 0.0);
        final tPost = sw.elapsedMicroseconds;

        // Raw top-K (enough to re-run any post-processing on the host):
        // y, x, score, and the segment the displacement map gives at (y, x).
        final raw = <List<num>>[];
        for (var k = 0; k < scRaw.length; k++) {
          final y = ptsRaw[2 * k], x = ptsRaw[2 * k + 1];
          if (y < 0 || y >= mapH || x < 0 || x >= mapW) continue;
          final o = (y * mapW + x) * 4;
          raw.add([y, x, scRaw[k], vmap[o], vmap[o + 1], vmap[o + 2], vmap[o + 3]]);
        }
        if (!warm) {
          perImage.add({
            'file': name,
            'group': group,
            'srcW': srcW,
            'srcH': srcH,
            'us': {'decode': tDecode, 'resize': tResize, 'inference': tInfer, 'post': tPost, 'total': tResize + tInfer + tPost},
            'segmentsDemo': segs.length,
            'raw': raw,
            'det': det.toJson(),
          });
          dk('EDGE $variant ${group == 'ids' ? 'id' : name} ${srcW}x$srcH decode=${tDecode ~/ 1000} '
              'resize=${tResize ~/ 1000} infer=${tInfer ~/ 1000} post=${tPost ~/ 1000} ms '
              'segs=${segs.length} squares=${det.squareCount} conf=${det.confidence.toStringAsFixed(3)}');
        }
        warm = false;
      }
      result['inputSize'] = size;
      result['map'] = [mapH, mapW];
      result['images'] = perImage;
      File('${outDir.path}/$variant.json').writeAsStringSync(jsonEncode(result));
      dk('EDGE $variant wrote ${perImage.length} images');
      interp.close();
    }
  }, timeout: const Timeout(Duration(minutes: 30)));

  // Round 2: u2netp through ONNX Runtime. Pre/post-processing follows rembg
  // (rembg/sessions/base.py normalize + sessions/u2netp.py predict):
  //   RGB -> resize to 320x320 -> / max pixel value -> (v - mean) / std with
  //   ImageNet mean (0.485, 0.456, 0.406), std (0.229, 0.224, 0.225) -> NCHW
  //   float32; output 0, channel 0, min-max normalised, * 255 -> uint8 mask.
  //   rembg resizes with PIL LANCZOS; here cv.resize INTER_AREA (see 1C.md).
  // Mask -> quad: package:edge_eval maskquad.dart. The 320x320 mask of each
  // image is saved as raw bytes so the host can redo the geometry.
  testWidgets('1C round 2: u2netp (ONNX Runtime) on fixtures', (tester) async {
    final files = await getApplicationSupportDirectory();
    final model = File('${files.path}/models/u2netp.onnx');
    expect(model.existsSync(), isTrue);
    final images = <File>[
      ...Directory('${files.path}/fixtures').listSync().whereType<File>(),
      ...Directory('${files.path}/ids').listSync().whereType<File>(),
    ]..sort((a, b) => a.path.compareTo(b.path));
    final outDir = Directory('${files.path}/edge_results')..createSync(recursive: true);
    final maskDir = Directory('${outDir.path}/u2netp_masks')..createSync(recursive: true);
    final result = <String, Object?>{'variant': 'u2netp', 'modelBytes': model.lengthSync()};

    final ort = OnnxRuntime();
    final session = await ort.createSession(model.path,
        options: OrtSessionOptions(providers: [OrtProvider.CPU], intraOpNumThreads: 4));
    result['inputNames'] = session.inputNames;
    result['outputNames'] = session.outputNames;
    result['inputs'] = await session.getInputInfo();
    result['outputs'] = await session.getOutputInfo();
    dk('U2 inputs=${result['inputs']}');
    dk('U2 outputs=${result['outputs']}');

    const size = 320;
    const mean = [0.485, 0.456, 0.406], std = [0.229, 0.224, 0.225];
    final perImage = <Map<String, Object?>>[];
    var warm = true;
    for (final imf in [images.first, ...images]) {
      final name = imf.uri.pathSegments.last;
      final group = imf.parent.uri.pathSegments.where((s) => s.isNotEmpty).last;
      final bytes = imf.readAsBytesSync();
      final sw = Stopwatch()..start();
      final bgr = cv.imdecode(bytes, cv.IMREAD_COLOR | cv.IMREAD_IGNORE_ORIENTATION);
      final tDecode = sw.elapsedMicroseconds;
      final srcW = bgr.cols, srcH = bgr.rows;

      sw.reset();
      final rgb = cv.cvtColor(bgr, cv.COLOR_BGR2RGB);
      final small = cv.resize(rgb, (size, size), interpolation: cv.INTER_AREA);
      final px = small.data;
      var maxV = 0;
      for (final v in px) {
        if (v > maxV) maxV = v;
      }
      final div = maxV < 1e-6 ? 1e-6 : maxV.toDouble();
      final input = Float32List(3 * size * size);
      for (var p = 0; p < size * size; p++) {
        for (var c = 0; c < 3; c++) {
          input[c * size * size + p] = ((px[3 * p + c] / div) - mean[c]) / std[c];
        }
      }
      final tResize = sw.elapsedMicroseconds;
      bgr.dispose();
      rgb.dispose();
      small.dispose();

      sw.reset();
      final inVal = await OrtValue.fromList(input, [1, 3, size, size]);
      final outs = await session.run({session.inputNames[0]: inVal});
      final o0 = outs[session.outputNames[0]]!;
      final outShape = o0.shape;
      final flat = await o0.asFlattenedList();
      await inVal.dispose();
      for (final v in outs.values) {
        await v.dispose();
      }
      final tInfer = sw.elapsedMicroseconds;

      sw.reset();
      // [1, 1, 320, 320]: channel 0 is the whole tensor.
      final pred = Float32List(size * size);
      for (var i = 0; i < size * size; i++) {
        pred[i] = (flat[i] as num).toDouble();
      }
      final mask = normaliseMask(pred);
      final det = detectFromMask(mask, size, size,
          srcW: srcW.toDouble(), srcH: srcH.toDouble(), confidenceThreshold: 0.0);
      final tPost = sw.elapsedMicroseconds;

      if (!warm) {
        File('${maskDir.path}/$name.bin').writeAsBytesSync(mask);
        perImage.add({
          'file': name,
          'group': group,
          'srcW': srcW,
          'srcH': srcH,
          'outShape': outShape,
          'us': {'decode': tDecode, 'resize': tResize, 'inference': tInfer, 'post': tPost, 'total': tResize + tInfer + tPost},
          'det': det.toJson(),
        });
        dk('U2 ${group == 'ids' ? 'id' : name} ${srcW}x$srcH out=$outShape decode=${tDecode ~/ 1000} '
            'resize=${tResize ~/ 1000} infer=${tInfer ~/ 1000} post=${tPost ~/ 1000} ms '
            'area=${det.mergedCount} conf=${det.confidence.toStringAsFixed(3)} fallback=${det.usedFallback}');
      }
      warm = false;
    }
    await session.close();
    result['inputSize'] = size;
    result['images'] = perImage;
    File('${outDir.path}/u2netp.json').writeAsStringSync(jsonEncode(result));
    dk('U2 wrote ${perImage.length} images');
  }, timeout: const Timeout(Duration(minutes: 30)));

  // Round 3: DocAligner (fastvit_sa24 heatmap model) through ONNX Runtime.
  // Pre-processing follows DocAligner docaligner/heatmap_reg/infer.py
  // `preprocess` (README: the image is passed in BGR, cv2 order):
  //   BGR image -> cb.imresize to 256x256 (cv2.resize INTER_LINEAR, aspect not
  //   kept, no centre crop) -> HWC to CHW -> float32 / 255 -> [1, 3, 256, 256].
  // Post-processing: package:edge_eval docaligner.dart (port of `postprocess`).
  // Each image's raw heatmap is saved (float32 bytes) so the host can redo it.
  testWidgets('1C round 3: DocAligner (ONNX Runtime) on fixtures', (tester) async {
    final files = await getApplicationSupportDirectory();
    final model = File('${files.path}/models/fastvit_sa24_h_e_bifpn_256_fp32.onnx');
    expect(model.existsSync(), isTrue);
    final images = <File>[
      ...Directory('${files.path}/fixtures').listSync().whereType<File>(),
      ...Directory('${files.path}/ids').listSync().whereType<File>(),
    ]..sort((a, b) => a.path.compareTo(b.path));
    final outDir = Directory('${files.path}/edge_results')..createSync(recursive: true);
    final hmDir = Directory('${outDir.path}/docaligner_heatmaps')..createSync(recursive: true);
    final result = <String, Object?>{'variant': 'docaligner', 'modelBytes': model.lengthSync()};

    String status(String key) =>
        File('/proc/self/status').readAsLinesSync().firstWhere((l) => l.startsWith(key), orElse: () => '$key ?');
    result['memBefore'] = {'VmRSS': status('VmRSS'), 'VmHWM': status('VmHWM')};

    final ort = OnnxRuntime();
    final swCold = Stopwatch()..start();
    final session = await ort.createSession(model.path,
        options: OrtSessionOptions(providers: [OrtProvider.CPU], intraOpNumThreads: 4));
    result['sessionCreateMs'] = swCold.elapsedMilliseconds;
    result['inputNames'] = session.inputNames;
    result['outputNames'] = session.outputNames;
    result['inputs'] = await session.getInputInfo();
    result['outputs'] = await session.getOutputInfo();
    dk('DA session create ${result['sessionCreateMs']} ms');
    dk('DA inputs=${result['inputs']}');
    dk('DA outputs=${result['outputs']}');

    const size = 256;
    final perImage = <Map<String, Object?>>[];
    var first = true;
    for (final imf in [images.first, ...images]) {
      final name = imf.uri.pathSegments.last;
      final group = imf.parent.uri.pathSegments.where((s) => s.isNotEmpty).last;
      final bytes = imf.readAsBytesSync();
      final sw = Stopwatch()..start();
      final bgr = cv.imdecode(bytes, cv.IMREAD_COLOR | cv.IMREAD_IGNORE_ORIENTATION);
      final tDecode = sw.elapsedMicroseconds;
      final srcW = bgr.cols, srcH = bgr.rows;

      sw.reset();
      final small = cv.resize(bgr, (size, size), interpolation: cv.INTER_LINEAR);
      final px = small.data; // BGR, HWC
      final input = Float32List(3 * size * size);
      for (var p = 0; p < size * size; p++) {
        for (var c = 0; c < 3; c++) {
          input[c * size * size + p] = px[3 * p + c] / 255.0;
        }
      }
      final tResize = sw.elapsedMicroseconds;
      bgr.dispose();
      small.dispose();

      sw.reset();
      final inVal = await OrtValue.fromList(input, [1, 3, size, size]);
      final outs = await session.run({session.inputNames[0]: inVal});
      final hmName = outs.containsKey('heatmap') ? 'heatmap' : session.outputNames[0];
      final hm = outs[hmName]!;
      final hmShape = hm.shape; // expected [1, 4, H, W]
      final flat = await hm.asFlattenedList();
      final others = <String, Object?>{};
      for (final e in outs.entries) {
        if (e.key == hmName) continue;
        final l = await e.value.asFlattenedList();
        others[e.key] = {'shape': e.value.shape, 'values': l.length <= 16 ? l : 'len ${l.length}'};
      }
      await inVal.dispose();
      for (final v in outs.values) {
        await v.dispose();
      }
      final tInfer = sw.elapsedMicroseconds;

      sw.reset();
      final ch = hmShape[1], hh = hmShape[2], hw = hmShape[3];
      final pred = Float32List(ch * hh * hw);
      for (var i = 0; i < pred.length; i++) {
        pred[i] = (flat[i] as num).toDouble();
      }
      final det = detectFromHeatmap(pred, hh, hw, srcW, srcH, confidenceThreshold: 0.0);
      final tPost = sw.elapsedMicroseconds;

      if (first) {
        result['firstRun'] = {'decode': tDecode, 'resize': tResize, 'inference': tInfer, 'post': tPost};
        dk('DA first (cold) run: infer=${tInfer ~/ 1000} post=${tPost ~/ 1000} ms');
      } else {
        File('${hmDir.path}/$name.f32').writeAsBytesSync(pred.buffer.asUint8List());
        perImage.add({
          'file': name,
          'group': group,
          'srcW': srcW,
          'srcH': srcH,
          'heatmapShape': hmShape,
          'otherOutputs': others,
          'us': {'decode': tDecode, 'resize': tResize, 'inference': tInfer, 'post': tPost, 'total': tResize + tInfer + tPost},
          'det': det.toJson(),
        });
        dk('DA ${group == 'ids' ? 'id' : name} ${srcW}x$srcH hm=$hmShape decode=${tDecode ~/ 1000} '
            'resize=${tResize ~/ 1000} infer=${tInfer ~/ 1000} post=${tPost ~/ 1000} ms '
            'corners=${det.squareCount} conf=${det.confidence.toStringAsFixed(3)} fallback=${det.usedFallback}');
      }
      first = false;
    }
    await session.close();
    result['memAfter'] = {'VmRSS': status('VmRSS'), 'VmHWM': status('VmHWM')};
    dk('DA memory before ${result['memBefore']} after ${result['memAfter']}');
    result['inputSize'] = size;
    result['images'] = perImage;
    File('${outDir.path}/docaligner.json').writeAsStringSync(jsonEncode(result));
    dk('DA wrote ${perImage.length} images');
  }, timeout: const Timeout(Duration(minutes: 30)));
}

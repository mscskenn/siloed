// Task 12: the edge model is NOT in git (83 MB), so a missing or wrong file must
// fail loudly here instead of failing later on the phone.
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

const modelPath = 'assets/models/fastvit_sa24_h_e_bifpn_256_fp32.onnx';
const modelBytes = 83084930;
const modelSha256 = '7f9f5a8935b2eb22b3ee0245d34996063f54562df390d34714af2d76928695bc';

void main() {
  test('the DocAligner model file exists with the expected size and SHA-256', () async {
    final f = File(modelPath);
    expect(f.existsSync(), isTrue,
        reason: 'missing $modelPath: copy it from private/models_download/docaligner/ (see assets/models/README.md)');
    expect(f.lengthSync(), modelBytes);
    final sink = Sha256().newHashSink();
    await for (final chunk in f.openRead()) {
      sink.add(chunk);
    }
    sink.close();
    final hash = await sink.hash();
    final hex = hash.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    expect(hex, modelSha256);
  });
}

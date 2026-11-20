import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

void main() {
  test('host: tflite_flutter loads the interpreter library', () {
    // A bogus model buffer forces the native library load first. An error about
    // the model (not about the library) means the library itself loaded.
    Object? err;
    try {
      Interpreter.fromBuffer(Uint8List.fromList(List.filled(64, 0)));
    } catch (e) {
      err = e;
    }
    // ignore: avoid_print
    print('HOST tflite result: ${err.runtimeType}: $err');
    final s = err.toString().toLowerCase();
    expect(s.contains('failed to load') || s.contains('could not open') || s.contains('cannot open'), isFalse,
        reason: 'native library did not load: $err');
  });
}

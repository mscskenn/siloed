@Tags(['device'])
library;

// Task 14 device test (the controller runs it with John, not the implementer).
// The real Android ImageDecoder behind the dockeeper/heic channel.
//
// Needs a HEIC sample (no personal photo in git) in the app's files dir:
//   files/fixtures/sample.heic   (debug build only; see tool/push_fixtures.sh)
// Run:
//   flutter test integration_test/heic_decoder_device_test.dart -d <phone>
// (this overwrites build/app/outputs/flutter-apk/app-debug.apk: rebuild before installing the app)
//
// Bar: the HEIC decodes to a JPEG that opencv reads as a non-empty image, and
// garbage bytes give UnsupportedImageException. If the sample is absent the
// test FAILS on purpose (it only runs when run deliberately).
import 'dart:io';
import 'dart:typed_data';

import 'package:dockeeper/ai/cleanup_engine.dart' show UnsupportedImageException;
import 'package:dockeeper/ai/heic_decoder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('a HEIC sample decodes to a JPEG that opencv can read', () async {
    final support = await getApplicationSupportDirectory();
    final sep = Platform.pathSeparator;
    final file = File('${support.path}${sep}fixtures${sep}sample.heic');
    if (!file.existsSync()) {
      fail('Missing ${file.path}. Put a HEIC sample there (the controller provides it with John); '
          'no personal photo is kept in git.');
    }
    final jpeg = await AndroidHeicDecoder().toJpeg(file.readAsBytesSync());
    expect(jpeg.length, greaterThan(1000));
    expect(jpeg[0], 0xFF);
    expect(jpeg[1], 0xD8);
    final m = cv.imdecode(jpeg, cv.IMREAD_COLOR | cv.IMREAD_IGNORE_ORIENTATION);
    try {
      expect(m.isEmpty, isFalse);
      expect(m.cols, greaterThan(0));
      expect(m.rows, greaterThan(0));
    } finally {
      m.dispose();
    }
  });

  test('bytes that are not an image give UnsupportedImageException', () async {
    await expectLater(
      AndroidHeicDecoder().toJpeg(Uint8List.fromList(List.filled(64, 7))),
      throwsA(isA<UnsupportedImageException>()),
    );
  });
}

// R7 part 2: can opencv_dart imdecode the HEIC made by heic_test.dart?
import 'dart:io';

import 'package:dartcv4/dartcv.dart' as cv;
import 'package:dockeeper_spike/spike_util.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('R7 HEIC through opencv imdecode', (tester) async {
    final d = await getApplicationSupportDirectory();
    final f = File('${d.path}/heic_sample.heic');
    if (!await f.exists()) {
      dk('HEIC opencv: no sample (heic_test.dart could not create one)');
      return;
    }
    try {
      final m = cv.imdecode(await f.readAsBytes(), cv.IMREAD_COLOR);
      dk('HEIC opencv_dart imdecode: ${m.isEmpty ? "returned EMPTY mat (cannot decode)" : "ok ${m.cols}x${m.rows}"}');
    } catch (e) {
      dk('HEIC opencv_dart imdecode FAILED: $e');
    }
  });
}

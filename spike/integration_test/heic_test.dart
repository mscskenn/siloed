// R7: can the phone create and decode HEIC? (HeifWriter + ImageDecoder).
// The opencv_dart imdecode step is in heic_opencv_test.dart (reads the file saved here).
import 'dart:io';
import 'dart:typed_data';

import 'package:dockeeper_spike/spike_util.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('R7 HEIC on device', (tester) async {
    const ch = MethodChannel('dkspike/heic');
    final res = await ch.invokeMapMethod<String, dynamic>(
        'heicRoundTrip', {'width': 640, 'height': 480});
    dk('HEIC native report: ${{
      for (final e in res!.entries)
        if (e.key != 'heicBytes') e.key: e.value
    }}');
    final heic = res['heicBytes'];
    if (heic is Uint8List) {
      dk('HEIC file created: ${heic.length} bytes, ftyp: '
          '${String.fromCharCodes(heic.sublist(4, 16).map((b) => b >= 32 && b < 127 ? b : 46))}');
      final d = await getApplicationSupportDirectory();
      await File('${d.path}/heic_sample.heic').writeAsBytes(heic);
    } else {
      dk('HEIC could not be created on this device: ${res['heifWriter']} ${res['error'] ?? ''}');
    }
  });
}

@Tags(['device'])
library;

// Task 3 device timing (ruling R4). Times OUR classes on the phone, profile
// mode only (debug JIT timings are not comparable):
//   flutter drive --profile --driver=test_driver/integration_test.dart \
//     --target=integration_test/crypto_timing_test.dart -d AB3S6R5425000511
import 'dart:convert';
import 'dart:typed_data';

import 'package:dockeeper/core/crypto/aead.dart';
import 'package:dockeeper/core/crypto/kdf.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

Future<List<int>> _timeRuns(int runs, Future<void> Function() body) async {
  final us = <int>[];
  for (var i = 0; i < runs; i++) {
    final sw = Stopwatch()..start();
    await body();
    sw.stop();
    us.add(sw.elapsedMicroseconds);
  }
  return us;
}

int _medianMs(List<int> us) {
  final s = List<int>.of(us)..sort();
  return s[s.length ~/ 2] ~/ 1000;
}

String _fmt(List<int> us) =>
    'runs ms=${us.map((u) => u ~/ 1000).toList()} median=${_medianMs(us)} ms';

void _log(String line) {
  // ignore: avoid_print
  print('DKTIME $line');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Argon2id at KdfParams.standard', (tester) async {
    _log('Cryptography.instance=${Cryptography.instance.runtimeType}');
    final pw = Uint8List.fromList(utf8.encode('correct horse battery staple'));
    final salt = Uint8List.fromList(List<int>.generate(16, (i) => i + 1));
    final us = await _timeRuns(3, () async {
      final k = await deriveArgon2idKey(pw, salt, KdfParams.standard);
      expect((await k.extractBytes()).length, 32);
    });
    final ms = _medianMs(us);
    _log('Argon2id ${KdfParams.standard.memoryKiB} KiB '
        'x${KdfParams.standard.iterations}: ${_fmt(us)} '
        'target <3000 ms -> ${ms < 3000 ? "PASS" : "FAIL"}');
    expect(ms, lessThan(3000));
  }, timeout: const Timeout(Duration(minutes: 10)));

  testWidgets('Aead seal+open of 20 x 1 MiB pieces', (tester) async {
    final key = SecretKey(List<int>.generate(32, (i) => i));
    const piece = 1024 * 1024;
    final data = Uint8List(piece);
    for (var i = 0; i < data.length; i++) {
      data[i] = (i * 31 + 7) & 0xff;
    }
    final us = await _timeRuns(3, () async {
      for (var n = 0; n < 20; n++) {
        final sealed = await Aead.seal(key, data);
        final back = await Aead.open(key, sealed);
        expect(back.length, piece);
        expect(back[piece - 1], data[piece - 1]);
      }
    });
    final ms = _medianMs(us);
    _log('Aead seal+open 20 x 1 MiB: ${_fmt(us)} '
        'target <2000 ms -> ${ms < 2000 ? "PASS" : "FAIL"}');
    expect(ms, lessThan(2000));
  }, timeout: const Timeout(Duration(minutes: 10)));
}

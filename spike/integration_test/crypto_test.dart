// Item 1: cryptography + cryptography_flutter on the phone.
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:cryptography_flutter/cryptography_flutter.dart';
import 'package:dockeeper_spike/spike_util.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('item 1a: AES-256-GCM 20 MB seal+open', (tester) async {
    FlutterCryptography.enable();
    final algo = AesGcm.with256bits();
    dk('ITEM1 AesGcm runtimeType=${algo.runtimeType}; '
        'Cryptography.instance=${Cryptography.instance.runtimeType}; '
        'FlutterCryptography.isPluginPresent=${FlutterCryptography.isPluginPresent}');

    final key = await algo.newSecretKey();
    final data = Uint8List(20 * 1024 * 1024);
    for (var i = 0; i < data.length; i++) {
      data[i] = (i * 31 + 7) & 0xff;
    }
    Uint8List? lastOpened;
    final us = await timeRuns(3, () async {
      final box = await algo.encrypt(data, secretKey: key);
      lastOpened = Uint8List.fromList(await algo.decrypt(box, secretKey: key));
    });
    expect(lastOpened!.length, data.length);
    var same = true;
    for (var i = 0; i < data.length; i += 997) {
      if (data[i] != lastOpened![i]) {
        same = false;
        break;
      }
    }
    expect(same, isTrue);
    dk('ITEM1 AES-256-GCM seal+open 20 MB (round trip verified): ${fmtMs(us)} '
        'target <2000 ms -> ${median(us) < 2000000 ? "PASS" : "FAIL"}');
  });

  testWidgets('item 1b: Argon2id', (tester) async {
    FlutterCryptography.enable();
    final pw = SecretKey('correct horse battery staple'.codeUnits);
    final salt = List<int>.generate(16, (i) => i + 1);

    Future<void> run(int mem, int iter, int par) async {
      final argon = Argon2id(
          memory: mem, parallelism: par, iterations: iter, hashLength: 32);
      dk('ITEM1 Argon2id runtimeType=${argon.runtimeType}');
      List<int>? out;
      final us = await timeRuns(3, () async {
        final k = await argon.deriveKey(secretKey: pw, nonce: salt);
        out = await k.extractBytes();
      });
      dk('ITEM1 Argon2id mem=$mem KiB iter=$iter par=$par: ${fmtMs(us)} '
          '(hash len ${out!.length}) target <3000 ms -> '
          '${median(us) < 3000000 ? "PASS" : "FAIL"}');
    }

    await run(65536, 3, 1);
    await run(19456, 2, 1);
  }, timeout: const Timeout(Duration(minutes: 10)));

  testWidgets('item 1 extra: AES-GCM variants (informational)', (tester) async {
    FlutterCryptography.enable();
    final data = Uint8List(20 * 1024 * 1024);
    for (var i = 0; i < data.length; i++) {
      data[i] = (i * 31 + 7) & 0xff;
    }

    Future<void> whole(String name, AesGcm algo) async {
      final key = await algo.newSecretKey();
      SecretBox? box;
      final encUs = await timeRuns(3, () async {
        box = await algo.encrypt(data, secretKey: key);
      });
      final decUs = await timeRuns(3, () async {
        await algo.decrypt(box!, secretKey: key);
      });
      dk('ITEM1X $name whole 20 MB: encrypt ${fmtMs(encUs)}; decrypt ${fmtMs(decUs)}; '
          'seal+open ~${((median(encUs) + median(decUs)) / 1000).toStringAsFixed(0)} ms');
    }

    await whole('FlutterAesGcm (native)', FlutterAesGcm.with256bits());
    await whole('BackgroundAesGcm (isolate, Dart)', BackgroundAesGcm.with256bits());
    await whole('DartAesGcm (same isolate)', DartAesGcm.with256bits());

    // Native in 1 MiB chunks (each chunk its own nonce + MAC).
    final algo = FlutterAesGcm.with256bits();
    final key = await algo.newSecretKey();
    const chunk = 1024 * 1024;
    final us = await timeRuns(3, () async {
      for (var off = 0; off < data.length; off += chunk) {
        final part = Uint8List.sublistView(data, off, off + chunk);
        final box = await algo.encrypt(part, secretKey: key);
        await algo.decrypt(box, secretKey: key);
      }
    });
    dk('ITEM1X FlutterAesGcm native, 20 x 1 MiB chunks seal+open: ${fmtMs(us)}');
  }, timeout: const Timeout(Duration(minutes: 10)));
}

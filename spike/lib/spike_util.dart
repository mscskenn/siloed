import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

const _logChannel = MethodChannel('dkspike/log');

/// Prints to the console AND to logcat with tag DKSPIKE (android.util.Log).
void dk(String message) {
  debugPrint('DKSPIKE: $message');
  if (!kIsWeb && Platform.isAndroid) {
    // Fire and forget; ignore failures (for example in host tests).
    _logChannel.invokeMethod<void>('log', message).catchError((_) {});
  }
}

/// Runs [body] [times] times, returns the elapsed microseconds of each run.
Future<List<int>> timeRuns(int times, Future<void> Function() body) async {
  final out = <int>[];
  for (var i = 0; i < times; i++) {
    final sw = Stopwatch()..start();
    await body();
    sw.stop();
    out.add(sw.elapsedMicroseconds);
  }
  return out;
}

int median(List<int> v) {
  final s = [...v]..sort();
  return s[s.length ~/ 2];
}

String fmtMs(List<int> us) =>
    'runs(ms)=${us.map((e) => (e / 1000).toStringAsFixed(0)).join(", ")} '
    'median=${(median(us) / 1000).toStringAsFixed(0)} ms';

/// getApplicationSupportDirectory() maps to <dataDir>/files on Android,
/// which is where tool/push_fixtures.sh copies fixtures (files/fixtures).
Future<Directory> fixturesDir() async {
  final d = await getApplicationSupportDirectory();
  return Directory('${d.path}/fixtures');
}

/// f06 = Fung's Garment receipt 20409 (file name from test/fixtures/corners.json).
const f06Name = '887050397_1881050676411802_6616437250798558644_n.jpg';

Future<File> f06File() async => File('${(await fixturesDir()).path}/$f06Name');

Future<List<String>> imageFilesIn(Directory d) async {
  if (!await d.exists()) return [];
  return d
      .list(recursive: true)
      .where((e) => e is File)
      .map((e) => e.path)
      .where((p) {
        final l = p.toLowerCase();
        return l.endsWith('.jpg') || l.endsWith('.jpeg') || l.endsWith('.png');
      })
      .toList();
}

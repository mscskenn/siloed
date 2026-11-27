@Tags(['release'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _apkPath = 'build/app/outputs/flutter-apk/app-release.apk';

/// The merged manifest of the release variant (app plus every plugin). Made by
/// cd android && gradlew :app:processReleaseMainManifest, which is quick and,
/// unlike a release build, does not touch the OpenCV keep-list.
const _mergedPath =
    'build/app/intermediates/merged_manifest/release/processReleaseMainManifest/AndroidManifest.xml';
const _appManifestPath = 'android/app/src/main/AndroidManifest.xml';

/// Finds apkanalyzer from ANDROID_HOME, ANDROID_SDK_ROOT, then the default
/// Windows SDK location. Returns null if none of them has it.
String? _findApkAnalyzer() {
  final env = Platform.environment;
  final script = Platform.isWindows ? 'apkanalyzer.bat' : 'apkanalyzer';
  final roots = <String>[
    if (env['ANDROID_HOME'] != null) env['ANDROID_HOME']!,
    if (env['ANDROID_SDK_ROOT'] != null) env['ANDROID_SDK_ROOT']!,
    if (env['LOCALAPPDATA'] != null)
      [env['LOCALAPPDATA']!, 'Android', 'Sdk'].join(Platform.pathSeparator),
  ];
  for (final root in roots) {
    final sep = Platform.pathSeparator;
    final path = '$root${sep}cmdline-tools${sep}latest${sep}bin$sep$script';
    if (File(path).existsSync()) return path;
  }
  return null;
}

/// apkanalyzer needs a Java runtime. Use JAVA_HOME if set, otherwise the JDK
/// bundled with Android Studio (the one Flutter uses on this machine).
Map<String, String> _javaEnvironment() {
  if (Platform.environment['JAVA_HOME'] != null) return {};
  const studioJdk = r'C:\Program Files\Android\Android Studio\jbr';
  if (Directory(studioJdk).existsSync()) return {'JAVA_HOME': studioJdk};
  return {};
}

void _expectPdfOnlySendFilter(String manifest) {
  expect(manifest, isNot(contains('android.intent.action.SEND_MULTIPLE')));

  final sendFilters =
      RegExp(r'<intent-filter\b[^>]*>([\s\S]*?)</intent-filter>')
          .allMatches(manifest)
          .map((m) => m.group(1)!)
          .where((body) => body.contains('android.intent.action.SEND'))
          .toList();

  expect(
    sendFilters,
    hasLength(1),
    reason: 'Expected exactly one ACTION_SEND intent-filter in manifest',
  );

  final filter = sendFilters.single;
  expect(filter, contains('android:name="android.intent.action.SEND"'));
  expect(filter, contains('android:name="android.intent.category.DEFAULT"'));
  expect(filter, contains('android:mimeType="application/pdf"'));
  expect(filter, isNot(contains('text/csv')));
  expect(filter, isNot(contains('image/*')));
  expect(filter, isNot(contains('*/*')));

  final mimeTypes = RegExp(r'android:mimeType="([^"]+)"')
      .allMatches(filter)
      .map((m) => m.group(1))
      .toSet();
  expect(mimeTypes, equals({'application/pdf'}));
}

void main() {
  final apk = File(_apkPath);

  test(
    'release APK manifest is offline, has no backup and is not debuggable',
    () {
      final analyzer = _findApkAnalyzer();
      if (analyzer == null) {
        fail(
          'apkanalyzer not found. Set ANDROID_HOME or ANDROID_SDK_ROOT to an '
          'Android SDK that has cmdline-tools/latest installed.',
        );
      }

      final result = Process.runSync(
        analyzer,
        ['manifest', 'print', _apkPath],
        environment: _javaEnvironment(),
        runInShell: Platform.isWindows,
      );
      expect(
        result.exitCode,
        0,
        reason: 'apkanalyzer failed: ${result.stderr}',
      );

      final manifest = result.stdout as String;
      expect(manifest, isNotEmpty);
      expect(manifest, isNot(contains('android.permission.INTERNET')));
      expect(
        manifest,
        isNot(contains('android.permission.ACCESS_NETWORK_STATE')),
      );
      expect(manifest, isNot(contains('android.permission.RECORD_AUDIO')));
      expect(
        manifest,
        isNot(contains('android.permission.READ_EXTERNAL_STORAGE')),
      );
      expect(
        manifest,
        isNot(contains('android.permission.WRITE_EXTERNAL_STORAGE')),
      );
      expect(manifest, contains('android:allowBackup="false"'));
      expect(manifest, contains('android:dataExtractionRules='));
      expect(manifest, contains('android:minSdkVersion="24"'));
      expect(manifest, contains('android.permission.CAMERA'));
      expect(manifest, isNot(contains('android:debuggable="true"')));
      _expectPdfOnlySendFilter(manifest);
    },
    skip: apk.existsSync()
        ? false
        : 'Release APK not built. Run: flutter build apk --release',
  );

  // Task 16: the camera permission is the only new one. The camera plugin also
  // asks for audio and storage; the app manifest removes them (spike row 4).
  final merged = File(_mergedPath);
  final app = File(_appManifestPath);
  final mergedFresh =
      merged.existsSync() &&
      !merged.lastModifiedSync().isBefore(app.lastModifiedSync());
  test(
    'merged release manifest: camera yes, PDF share yes; audio, storage and network no',
    () {
      final manifest = merged.readAsStringSync();
      final permissions = RegExp(r'<uses-permission[^>]*android:name="([^"]+)"')
          .allMatches(manifest)
          .map((m) => m.group(1))
          .toSet();
      expect(permissions, contains('android.permission.CAMERA'));
      for (final banned in [
        'android.permission.INTERNET',
        'android.permission.ACCESS_NETWORK_STATE',
        'android.permission.RECORD_AUDIO',
        'android.permission.READ_EXTERNAL_STORAGE',
        'android.permission.WRITE_EXTERNAL_STORAGE',
      ]) {
        expect(permissions, isNot(contains(banned)), reason: banned);
      }
      expect(manifest, contains('android:allowBackup="false"'));
      _expectPdfOnlySendFilter(manifest);
    },
    skip: mergedFresh
        ? false
        : 'Merged manifest missing or older than the app manifest. Run: '
              'cd android && gradlew :app:processReleaseMainManifest',
  );
}

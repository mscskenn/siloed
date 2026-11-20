@Tags(['release'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _apkPath = 'build/app/outputs/flutter-apk/app-release.apk';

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
      expect(manifest, contains('android:allowBackup="false"'));
      expect(manifest, isNot(contains('android:debuggable="true"')));
    },
    skip: apk.existsSync()
        ? false
        : 'Release APK not built. Run: flutter build apk --release',
  );
}

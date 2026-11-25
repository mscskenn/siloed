import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../vault/atomic_file.dart';

/// Settings that must be readable before the vault is unlocked: the language,
/// the text-size choice, the wrong-password counters (so killing the app does
/// not reset the slow-down) and whether fingerprint unlock is on (it only
/// decides whether the lock screen shows the fingerprint button; the key itself
/// sits in the Android Keystore). Stored as plain JSON in `<root>/prefs.json`.
/// None of this is secret; nothing else may be added here (no hint, no document
/// counts).
class PreUnlockPrefs {
  final String? languageCode;
  final int failedAttempts;
  final int? lastFailureMs;
  final bool fingerprintEnabled;
  final bool largeText;

  const PreUnlockPrefs({
    this.languageCode,
    this.failedAttempts = 0,
    this.lastFailureMs,
    this.fingerprintEnabled = false,
    this.largeText = false,
  });

  static const List<String> _languages = ['en', 'tl'];

  static File _file(Directory root) =>
      File('${root.path}${Platform.pathSeparator}prefs.json');

  /// A missing, unreadable or malformed file gives the defaults; this never
  /// throws. An invalid single value falls back to that field's default.
  static PreUnlockPrefs load(Directory root) {
    try {
      final json = jsonDecode(_file(root).readAsStringSync());
      if (json is! Map) return const PreUnlockPrefs();
      final lang = json['languageCode'];
      final failed = json['failedAttempts'];
      final last = json['lastFailureMs'];
      final fingerprint = json['fingerprintEnabled'];
      final large = json['largeText'];
      return PreUnlockPrefs(
        languageCode: _languages.contains(lang) ? lang as String : null,
        failedAttempts: failed is int && failed > 0 ? failed : 0,
        lastFailureMs: last is int ? last : null,
        fingerprintEnabled: fingerprint is bool ? fingerprint : false,
        largeText: large is bool ? large : false,
      );
    } catch (_) {
      return const PreUnlockPrefs();
    }
  }

  Future<void> save(Directory root) async {
    await root.create(recursive: true);
    final json = <String, dynamic>{
      'languageCode': languageCode,
      'failedAttempts': failedAttempts,
      'lastFailureMs': lastFailureMs,
      'fingerprintEnabled': fingerprintEnabled,
      'largeText': largeText,
    };
    await AtomicFile.write(
      _file(root),
      Uint8List.fromList(utf8.encode(jsonEncode(json))),
    );
  }

  /// Pass [clearLanguage] / [clearLastFailure] to set those fields to null.
  PreUnlockPrefs copyWith({
    String? languageCode,
    bool clearLanguage = false,
    int? failedAttempts,
    int? lastFailureMs,
    bool clearLastFailure = false,
    bool? fingerprintEnabled,
    bool? largeText,
  }) => PreUnlockPrefs(
    languageCode: clearLanguage ? null : (languageCode ?? this.languageCode),
    failedAttempts: failedAttempts ?? this.failedAttempts,
    lastFailureMs: clearLastFailure
        ? null
        : (lastFailureMs ?? this.lastFailureMs),
    fingerprintEnabled: fingerprintEnabled ?? this.fingerprintEnabled,
    largeText: largeText ?? this.largeText,
  );
}

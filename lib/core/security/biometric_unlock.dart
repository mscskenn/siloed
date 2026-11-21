import 'dart:convert';

import 'package:biometric_storage/biometric_storage.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodChannel, PlatformException;

/// The stored fingerprint key can no longer be read: the fingerprints on the
/// phone changed (Android made the Keystore key unusable), the store is gone,
/// or the value is damaged. Not thrown for a cancel, a finger that was not
/// recognised, a lockout or "Use password": those return null.
class FingerprintKeyGone implements Exception {
  const FingerprintKeyGone();
  @override
  String toString() => 'FingerprintKeyGone';
}

/// Fingerprint unlock cannot be turned on because the phone has no enrolled
/// fingerprint (or no screen lock).
class FingerprintNotSetUp implements Exception {
  const FingerprintNotSetUp();
  @override
  String toString() => 'FingerprintNotSetUp';
}

/// The person closed the system prompt while turning fingerprint unlock on.
/// Nothing was stored.
class FingerprintCancelled implements Exception {
  const FingerprintCancelled();
  @override
  String toString() => 'FingerprintCancelled';
}

/// Fingerprint unlock. The secret is the vault's data key, kept behind an
/// Android Keystore key that needs a fingerprint on every use.
abstract class BiometricUnlock {
  /// True when this phone can really do it. Never shows a prompt; any error
  /// gives false.
  Future<bool> isAvailable();

  /// Stores [dataKey] behind the fingerprint. Shows the system prompt. Throws
  /// [FingerprintNotSetUp] or [FingerprintCancelled]; nothing is left behind
  /// when it throws.
  Future<void> enable(SecretKey dataKey);

  /// Shows the fingerprint prompt. Returns the data key, or null when the
  /// person cancelled, used the password button, was not recognised or is
  /// locked out. Throws [FingerprintKeyGone] when the key can no longer be
  /// read.
  Future<SecretKey?> unlock();

  /// Removes the stored key. Never throws because something is missing.
  Future<void> disable();
}

/// Texts for the system prompt, read when the prompt is about to show so a
/// language change is picked up.
typedef BiometricPromptTexts = ({String title, String cancelButton});

/// [BiometricUnlock] on the real Android Keystore through biometric_storage.
///
/// Facts from the package source (5.0.1):
///  * `getStorage` only remembers the store's name; the Keystore key is made
///    on the first write, which itself shows the prompt. There is no
///    prompt-free way to make the key, so [isAvailable] relies on
///    `canAuthenticate()`, which can say yes when no fingerprint is enrolled;
///    [enable] then fails with [FingerprintNotSetUp].
///  * With `authenticationValidityDurationSeconds: -1` every read needs a
///    fingerprint (the key is created with a zero-second validity).
///  * A cancel, the "Use password" button and a system cancel arrive as
///    `AuthException` (codes userCanceled / canceled / timeout). A lockout and
///    other prompt errors arrive as `AuthException` with code unknown.
///  * When Android invalidates the key (a fingerprint was added), the plugin
///    deletes the store itself and `read()` returns null with no prompt.
class KeystoreBiometricUnlock implements BiometricUnlock {
  KeystoreBiometricUnlock({required this.promptTexts});

  /// Called each time a prompt is shown.
  final BiometricPromptTexts Function() promptTexts;

  /// Prompt-free native check in MainActivity: the phone has a secure lock
  /// screen AND a strong fingerprint is enrolled. (biometric_storage's
  /// canAuthenticate() says yes even with no screen lock, and then the
  /// Keystore key cannot be made.)
  static const String deviceChannelName = 'com.mscskenn.dockeeper/device';
  static const String deviceReadyMethod = 'isSecureWithStrongBiometric';
  static const MethodChannel _deviceChannel = MethodChannel(deviceChannelName);

  static const String storeName = 'dockeeper_data_key';
  static const int _keyLength = 32;

  PromptInfo _promptInfo() {
    final t = promptTexts();
    return PromptInfo(
      androidPromptInfo: AndroidPromptInfo(
        title: t.title,
        negativeButton: t.cancelButton,
        confirmationRequired: false,
      ),
    );
  }

  Future<BiometricStorageFile> _store() => BiometricStorage().getStorage(
    storeName,
    options: StorageFileInitOptions(
      authenticationRequired: true,
      // -1: a fingerprint is needed on every use of the key.
      authenticationValidityDurationSeconds: -1,
      androidBiometricOnly: true,
    ),
    promptInfo: _promptInfo(),
  );

  @override
  Future<bool> isAvailable() async {
    try {
      // Any channel error, missing plugin or null counts as not available.
      final ready = await _deviceChannel.invokeMethod<bool>(deviceReadyMethod);
      if (ready != true) return false;
      return await BiometricStorage().canAuthenticate() ==
          CanAuthenticateResponse.success;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> enable(SecretKey dataKey) async {
    final bytes = Uint8List.fromList(await dataKey.extractBytes());
    if (bytes.length != _keyLength) {
      throw ArgumentError('The data key must be 32 bytes');
    }
    final BiometricStorageFile store;
    try {
      store = await _store();
    } catch (e) {
      debugPrint('Fingerprint store failed (${e.runtimeType})');
      rethrow;
    }
    try {
      await store.write(base64Encode(bytes), promptInfo: _promptInfo());
    } on AuthException catch (e) {
      await _quietDelete(store);
      if (e.code == AuthExceptionCode.userCanceled ||
          e.code == AuthExceptionCode.canceled ||
          e.code == AuthExceptionCode.timeout) {
        throw const FingerprintCancelled();
      }
      rethrow;
    } on PlatformException catch (e) {
      await _quietDelete(store);
      // Key creation fails with "At least one biometric must be enrolled"
      // (measured in the spike) or "Secure lock screen must be enabled" when
      // the phone has no fingerprint or no screen lock.
      final text = '${e.message} ${e.details}';
      if (text.contains('biometric must be enrolled') ||
          text.contains('lock screen must be enabled')) {
        throw const FingerprintNotSetUp();
      }
      rethrow;
    } catch (_) {
      await _quietDelete(store);
      rethrow;
    }
  }

  @override
  Future<SecretKey?> unlock() async {
    final String? value;
    try {
      final store = await _store();
      value = await store.read(promptInfo: _promptInfo());
    } on AuthException {
      // Cancel, "Use password", timeout, system cancel, lockout: stay locked.
      return null;
    } catch (e) {
      // Anything else means the key or store is not usable.
      debugPrint('Fingerprint read failed (${e.runtimeType})');
      throw const FingerprintKeyGone();
    }
    // Null without a prompt: Android invalidated the key (fingerprints
    // changed) or the store is gone.
    if (value == null) throw const FingerprintKeyGone();
    final Uint8List bytes;
    try {
      bytes = base64Decode(value);
    } on FormatException {
      throw const FingerprintKeyGone();
    }
    if (bytes.length != _keyLength) throw const FingerprintKeyGone();
    return SecretKey(bytes);
  }

  @override
  Future<void> disable() async {
    try {
      await _quietDelete(await _store());
    } catch (e) {
      debugPrint('Fingerprint store removal failed (${e.runtimeType})');
    }
  }

  Future<void> _quietDelete(BiometricStorageFile store) async {
    try {
      await store.delete(promptInfo: _promptInfo());
    } catch (e) {
      debugPrint('Fingerprint store removal failed (${e.runtimeType})');
    }
  }
}

/// In-memory [BiometricUnlock] for tests and the app's test injection.
class FakeBiometricUnlock implements BiometricUnlock {
  FakeBiometricUnlock({this.available = true});

  bool available;

  /// Throws from [enable] when set (for example [FingerprintNotSetUp]).
  Object? enableError;

  /// Outcomes for the next [unlock] calls, used in order. Each is a
  /// [SecretKey], null (cancel) or an exception to throw. When empty, [unlock]
  /// returns the stored key, or throws [FingerprintKeyGone] if none.
  final List<Object?> scriptedUnlocks = [];

  /// Waits before [enable] returns (to test a lock during the prompt).
  Future<void>? enableGate;

  /// Waits before [unlock] returns (to test the prompt being open).
  Future<void>? unlockGate;

  List<int>? _stored;
  int enableCalls = 0;
  int unlockCalls = 0;
  int disableCalls = 0;
  int isAvailableCalls = 0;

  /// The bytes held for the fingerprint, or null.
  List<int>? get storedBytes => _stored;
  bool get hasStoredKey => _stored != null;

  @override
  Future<bool> isAvailable() async {
    isAvailableCalls++;
    return available;
  }

  @override
  Future<void> enable(SecretKey dataKey) async {
    enableCalls++;
    final err = enableError;
    if (err != null) throw err;
    final bytes = List<int>.of(await dataKey.extractBytes());
    final gate = enableGate;
    if (gate != null) await gate;
    _stored = bytes;
  }

  @override
  Future<SecretKey?> unlock() async {
    unlockCalls++;
    final gate = unlockGate;
    if (gate != null) await gate;
    if (scriptedUnlocks.isNotEmpty) {
      final next = scriptedUnlocks.removeAt(0);
      if (next == null) return null;
      if (next is SecretKey) return next;
      throw next;
    }
    final stored = _stored;
    if (stored == null) throw const FingerprintKeyGone();
    return SecretKey(List<int>.of(stored));
  }

  @override
  Future<void> disable() async {
    disableCalls++;
    _stored = null;
  }
}

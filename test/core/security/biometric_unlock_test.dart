import 'dart:convert';
import 'dart:typed_data';

import 'package:biometric_storage/biometric_storage.dart';
import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/security/biometric_unlock.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart'
    show MethodChannel, PlatformException;
import 'package:flutter_test/flutter_test.dart';

/// A stand-in for the Android plugin, so [KeystoreBiometricUnlock] can be
/// tested without a phone. It records how the store was set up.
class _FakePlatform extends BiometricStorage {
  _FakePlatform() : super.create();

  CanAuthenticateResponse can = CanAuthenticateResponse.success;
  Object? canError;
  String? stored;
  Object? writeError;
  Object? readError;
  StorageFileInitOptions? lastOptions;
  PromptInfo? lastReadPrompt;
  int deletes = 0;
  int initCalls = 0;

  @override
  Future<CanAuthenticateResponse> canAuthenticate() async {
    if (canError != null) throw canError!;
    return can;
  }

  @override
  Future<bool> linuxCheckAppArmorError() async => false;

  @override
  Future<BiometricStorageFile> getStorage(
    String name, {
    StorageFileInitOptions? options,
    bool forceInit = false,
    PromptInfo promptInfo = PromptInfo.defaultValues,
  }) async {
    initCalls++;
    lastOptions = options;
    return BiometricStorageFile(this, name, promptInfo);
  }

  @override
  Future<String?> read(String name, PromptInfo promptInfo) async {
    lastReadPrompt = promptInfo;
    if (readError != null) throw readError!;
    return stored;
  }

  @override
  Future<bool?> delete(String name, PromptInfo promptInfo) async {
    deletes++;
    final had = stored != null;
    stored = null;
    return had;
  }

  @override
  Future<void> write(String name, String content, PromptInfo promptInfo) async {
    if (writeError != null) throw writeError!;
    stored = content;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FakePlatform platform;
  late String title;
  late KeystoreBiometricUnlock unlock;
  final keyBytes = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));

  setUp(() {
    platform = _FakePlatform();
    BiometricStorage.instance = platform;
    title = 'Open Document Keeper';
    unlock = KeystoreBiometricUnlock(
      promptTexts: () => (title: title, cancelButton: 'Use password'),
    );
  });

  group('KeystoreBiometricUnlock', () {
    test('the store needs a fingerprint on every use', () async {
      await unlock.enable(SecretKey(keyBytes));
      final o = platform.lastOptions!;
      expect(o.authenticationRequired, isTrue);
      expect(o.authenticationValidityDurationSeconds, -1);
      expect(o.androidBiometricOnly, isTrue);
    });

    test('enable stores the 32 key bytes as base64; unlock returns them', () async {
      await unlock.enable(SecretKey(keyBytes));
      expect(base64Decode(platform.stored!), keyBytes);
      final k = await unlock.unlock();
      expect(await k!.extractBytes(), keyBytes);
    });

    test('prompt texts are read when the prompt is shown', () async {
      await unlock.enable(SecretKey(keyBytes));
      title = 'Buksan ang Document Keeper';
      await unlock.unlock();
      final p = platform.lastReadPrompt!.androidPromptInfo;
      expect(p.title, 'Buksan ang Document Keeper');
      expect(p.negativeButton, 'Use password');
    });

    test('a cancel, a timeout, a lockout or a system cancel returns null', () async {
      await unlock.enable(SecretKey(keyBytes));
      for (final code in AuthExceptionCode.values) {
        platform.readError = AuthException(code, 'x');
        expect(await unlock.unlock(), isNull, reason: '$code');
      }
      // The stored key is still there for next time.
      expect(platform.stored, isNotNull);
    });

    test('null without a prompt (key invalidated) is FingerprintKeyGone', () async {
      // The plugin deletes the store and returns null when Android has made
      // the key unusable after a new fingerprint.
      platform.stored = null;
      await expectLater(unlock.unlock(), throwsA(isA<FingerprintKeyGone>()));
    });

    test('a stored value of the wrong length or not base64 is FingerprintKeyGone', () async {
      for (final bad in [base64Encode(List<int>.filled(31, 1)), 'not base64!!', '']) {
        platform.stored = bad;
        await expectLater(
          unlock.unlock(),
          throwsA(isA<FingerprintKeyGone>()),
          reason: bad,
        );
      }
    });

    test('an unexpected platform error is FingerprintKeyGone, not a crash', () async {
      final saved = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {}; // keep output clean
      addTearDown(() => debugPrint = saved);
      platform.readError = PlatformException(code: 'Unexpected Error');
      await expectLater(unlock.unlock(), throwsA(isA<FingerprintKeyGone>()));
    });

    test('no fingerprint enrolled: FingerprintNotSetUp and nothing left behind', () async {
      platform.writeError = PlatformException(
        code: 'Unexpected Error',
        message:
            'At least one biometric must be enrolled to create keys requiring user authentication for every use',
      );
      await expectLater(
        unlock.enable(SecretKey(keyBytes)),
        throwsA(isA<FingerprintNotSetUp>()),
      );
      expect(platform.stored, isNull);
      expect(platform.deletes, greaterThanOrEqualTo(1));
    });

    test('closing the prompt while enabling is FingerprintCancelled', () async {
      platform.writeError = AuthException(AuthExceptionCode.userCanceled, 'x');
      await expectLater(
        unlock.enable(SecretKey(keyBytes)),
        throwsA(isA<FingerprintCancelled>()),
      );
      expect(platform.stored, isNull);
      expect(platform.deletes, greaterThanOrEqualTo(1));
    });

    test('a key that is not 32 bytes is refused before anything is stored', () async {
      await expectLater(
        unlock.enable(SecretKey(Uint8List(16))),
        throwsArgumentError,
      );
      expect(platform.initCalls, 0);
      expect(platform.stored, isNull);
    });

    test('disable removes the store and never throws', () async {
      await unlock.enable(SecretKey(keyBytes));
      await unlock.disable();
      expect(platform.stored, isNull);
      await unlock.disable(); // nothing left: still fine
    });

    test('isAvailable is false for every plugin answer but success, never throws', () async {
      for (final r in CanAuthenticateResponse.values) {
        platform.can = r;
        expect(await unlock.isAvailable(), isFalse, reason: '$r');
      }
      platform.canError = StateError('boom');
      expect(await unlock.isAvailable(), isFalse);
    });

    group('isAvailable and the secure-lock-screen check', () {
      const channel = MethodChannel(KeystoreBiometricUnlock.deviceChannelName);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var calls = 0;

      void answer(Future<Object?> Function() f) {
        messenger.setMockMethodCallHandler(channel, (call) {
          calls++;
          expect(call.method, KeystoreBiometricUnlock.deviceReadyMethod);
          return f();
        });
      }

      setUp(() => calls = 0);
      tearDown(() => messenger.setMockMethodCallHandler(channel, null));

      test('channel false + plugin ok -> false', () async {
        answer(() async => false);
        expect(await unlock.isAvailable(), isFalse);
        expect(calls, 1);
      });

      test('channel true + plugin not ok -> false', () async {
        answer(() async => true);
        platform.can = CanAuthenticateResponse.errorNoBiometricEnrolled;
        expect(await unlock.isAvailable(), isFalse);
      });

      test('channel throws -> false', () async {
        answer(() async => throw PlatformException(code: 'boom'));
        expect(await unlock.isAvailable(), isFalse);
      });

      test('channel null -> false', () async {
        answer(() async => null);
        expect(await unlock.isAvailable(), isFalse);
      });

      test('both ok -> true', () async {
        answer(() async => true);
        expect(await unlock.isAvailable(), isTrue);
      });
    });
  });

  group('FakeBiometricUnlock', () {
    final key = SecretKey(List<int>.generate(32, (i) => 200 - i));

    test('enable stores the key and unlock returns an equal key', () async {
      final f = FakeBiometricUnlock();
      await f.enable(key);
      expect(f.hasStoredKey, isTrue);
      expect(await (await f.unlock())!.extractBytes(), await key.extractBytes());
    });

    test('unlock after disable throws FingerprintKeyGone', () async {
      final f = FakeBiometricUnlock();
      await f.enable(key);
      await f.disable();
      expect(f.hasStoredKey, isFalse);
      await expectLater(f.unlock(), throwsA(isA<FingerprintKeyGone>()));
    });

    test('scripted outcomes are used in order, then the stored key', () async {
      final f = FakeBiometricUnlock();
      await f.enable(key);
      f.scriptedUnlocks.addAll([null, const FingerprintKeyGone()]);
      expect(await f.unlock(), isNull);
      await expectLater(f.unlock(), throwsA(isA<FingerprintKeyGone>()));
      expect(await f.unlock(), isNotNull);
      expect(f.unlockCalls, 3);
    });

    test('enable can be scripted to fail and then stores nothing', () async {
      final f = FakeBiometricUnlock()..enableError = const FingerprintNotSetUp();
      await expectLater(f.enable(key), throwsA(isA<FingerprintNotSetUp>()));
      expect(f.hasStoredKey, isFalse);
    });
  });
}

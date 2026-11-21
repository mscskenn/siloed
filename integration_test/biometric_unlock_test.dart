@Tags(['device'])
library;

// Task 9 device test: the REAL Keystore-bound fingerprint store on the phone.
// A person must touch the sensor twice (once to store, once to read).
//   flutter test integration_test/biometric_unlock_test.dart -d AB3S6R5425000511
//
// Manual checks done by hand with John and recorded in docs/spike-results.md
// (not part of this test): background and relaunch, and adding a new
// fingerprint in Android settings (unlock() must then throw
// FingerprintKeyGone and the password must still work).
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/security/biometric_unlock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('enable, unlock, disable with the real fingerprint store', (
    tester,
  ) async {
    final unlock = KeystoreBiometricUnlock(
      promptTexts: () =>
          (title: 'Document Keeper test', cancelButton: 'Use password'),
    );
    expect(await unlock.isAvailable(), isTrue);

    final rnd = Random.secure();
    final bytes = List<int>.generate(32, (_) => rnd.nextInt(256));

    // Prompt 1: touch the sensor.
    await unlock.enable(SecretKey(bytes));

    // Prompt 2: touch the sensor.
    final key = await unlock.unlock();
    expect(key, isNotNull, reason: 'the prompt was cancelled or not recognised');
    expect(await key!.extractBytes(), bytes);

    await unlock.disable();

    // The store is gone (the plugin returns null without a prompt), which
    // KeystoreBiometricUnlock reports as FingerprintKeyGone.
    await expectLater(unlock.unlock(), throwsA(isA<FingerprintKeyGone>()));
  });
}

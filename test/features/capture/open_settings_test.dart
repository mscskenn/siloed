// Task 16 (ruling 6): the open-settings call goes over the device channel and
// a failure never throws.
import 'package:dockeeper/features/capture/open_settings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(deviceChannelName);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('calls openAppSettings on the device channel', () async {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return null;
        });
    await openAppSettings();
    expect(calls, ['openAppSettings']);
    expect(deviceChannelName, 'com.mscskenn.dockeeper/device');
  });

  test('a platform error is caught', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(code: 'settings_failed');
        });
    await openAppSettings();
  });

  test('no native side is caught', () async {
    await openAppSettings();
  });
}

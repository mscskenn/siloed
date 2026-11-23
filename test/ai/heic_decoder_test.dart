// Task 14: the Dart side of the HEIC channel (the native side runs on the phone).

import 'package:dockeeper/ai/cleanup_engine.dart' show UnsupportedImageException;
import 'package:dockeeper/ai/heic_decoder.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(heicChannelName);
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('sends the bytes to toJpeg and returns the JPEG', () async {
    MethodCall? seen;
    messenger.setMockMethodCallHandler(channel, (call) async {
      seen = call;
      return Uint8List.fromList([0xFF, 0xD8, 1]);
    });
    final out = await AndroidHeicDecoder().toJpeg(Uint8List.fromList([5, 6, 7]));
    expect(seen!.method, 'toJpeg');
    expect(seen!.arguments, Uint8List.fromList([5, 6, 7]));
    expect(out, [0xFF, 0xD8, 1]);
  });

  test('a PlatformException becomes UnsupportedImageException', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => throw PlatformException(code: 'decode_failed', message: 'bad'));
    await expectLater(AndroidHeicDecoder().toJpeg(Uint8List(3)), throwsA(isA<UnsupportedImageException>()));
  });

  test('an empty answer becomes UnsupportedImageException', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => Uint8List(0));
    await expectLater(AndroidHeicDecoder().toJpeg(Uint8List(3)), throwsA(isA<UnsupportedImageException>()));
  });

  test('no native side (MissingPluginException) becomes UnsupportedImageException', () async {
    await expectLater(AndroidHeicDecoder().toJpeg(Uint8List(3)), throwsA(isA<UnsupportedImageException>()));
  });
}

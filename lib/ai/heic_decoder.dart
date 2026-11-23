// Task 14 (ruling 9): HEIC/HEIF to JPEG, in memory.
//
// opencv cannot decode HEIC (docs/spike-results.md, HEIC section). Android's
// ImageDecoder (API 28+) can, and it applies the HEIC orientation. The JPEG
// is only a working intermediate: the HEIC original stays as stored and no
// file is written.

import 'package:flutter/services.dart';

import 'cleanup_engine.dart' show UnsupportedImageException;

abstract class HeicDecoder {
  /// Decodes [heic] and returns it as JPEG (quality 95), upright.
  /// Throws [UnsupportedImageException] when it cannot be decoded (below
  /// Android 9, or a damaged file).
  Future<Uint8List> toJpeg(Uint8List heic);
}

/// Talks to `MainActivity.kt` over the `dockeeper/heic` channel. The native
/// side decodes on a background thread, never the Android main thread.
class AndroidHeicDecoder implements HeicDecoder {
  AndroidHeicDecoder({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(heicChannelName);

  final MethodChannel _channel;

  @override
  Future<Uint8List> toJpeg(Uint8List heic) async {
    try {
      final out = await _channel.invokeMethod<Uint8List>('toJpeg', heic);
      if (out == null || out.isEmpty) {
        throw const UnsupportedImageException('The HEIC image could not be decoded');
      }
      return out;
    } on PlatformException catch (e) {
      throw UnsupportedImageException('The HEIC image could not be decoded (${e.message ?? e.code})');
    } on MissingPluginException {
      throw const UnsupportedImageException('HEIC images are not supported on this device');
    }
  }
}

const heicChannelName = 'dockeeper/heic';

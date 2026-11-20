// Spike home screen for the interactive checks run by a human in Task 1B.
// Buttons print on screen AND to logcat with tag DKSPIKE.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:biometric_storage/biometric_storage.dart';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'jpeg_util.dart';
import 'spike_util.dart';

void main() => runApp(const SpikeApp());

class SpikeApp extends StatelessWidget {
  const SpikeApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'dockeeper spike',
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.teal),
        home: const SpikeHome(),
      );
}

class SpikeHome extends StatefulWidget {
  const SpikeHome({super.key});
  @override
  State<SpikeHome> createState() => _SpikeHomeState();
}

class _SpikeHomeState extends State<SpikeHome> {
  static const _storeName = 'dkspike_bio_store';
  final _lines = <String>[];
  bool _busy = false;

  void _log(String s) {
    dk(s);
    if (!mounted) return;
    setState(() => _lines.add('${DateTime.now().toIso8601String().substring(11, 19)}  $s'));
  }

  Future<File> _expectedFile() async {
    final d = await getApplicationSupportDirectory();
    return File('${d.path}/bio_expected.b64');
  }

  Future<void> _run(String name, Future<void> Function() body) async {
    if (_busy) return;
    setState(() => _busy = true);
    _log('--- $name ---');
    try {
      await body();
    } catch (e, st) {
      _log('EXCEPTION in $name: $e (${e.runtimeType})\n$st');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<BiometricStorageFile> _store() => BiometricStorage().getStorage(
        _storeName,
        options: StorageFileInitOptions(
          authenticationRequired: true,
          authenticationValidityDurationSeconds: -1, // prompt on every use
          androidBiometricOnly: true,
        ),
        promptInfo: const PromptInfo(
          androidPromptInfo: AndroidPromptInfo(
            title: 'Spike: confirm fingerprint',
            negativeButton: 'Cancel',
          ),
        ),
      );

  Future<void> _bioCreate() => _run('Biometric: create store', () async {
        final can = await BiometricStorage().canAuthenticate();
        _log('canAuthenticate: $can');
        final s = await _store();
        final rnd = Random.secure();
        final bytes = Uint8List.fromList(List.generate(32, (_) => rnd.nextInt(256)));
        final b64 = base64Encode(bytes);
        _log('writing 32 random bytes (a fingerprint prompt may appear)...');
        await s.write(b64);
        await (await _expectedFile()).writeAsString(b64);
        _log('write OK. Expected value saved to app files dir (random test bytes only).');
      });

  Future<void> _bioRead() => _run('Biometric: read', () async {
        final s = await _store();
        _log('reading (fingerprint prompt expected)...');
        final got = await s.read();
        final f = await _expectedFile();
        final expected = await f.exists() ? await f.readAsString() : null;
        _log('read returned ${got == null ? "null" : "${got.length} chars"}; '
            'expected saved: ${expected != null}; '
            'MATCH: ${got != null && got == expected}');
      });

  Future<void> _bioDelete() => _run('Biometric: delete store', () async {
        final s = await _store();
        await s.delete();
        final f = await _expectedFile();
        if (await f.exists()) await f.delete();
        _log('store deleted (and expected-value file removed)');
      });

  Future<void> _cameraCapture() => _run('Camera: capture', () async {
        final cams = await availableCameras();
        _log('cameras: ${cams.map((c) => "${c.name}/${c.lensDirection.name}").join(", ")}');
        final back = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back,
            orElse: () => cams.first);
        final c = CameraController(back, ResolutionPreset.max, enableAudio: false);
        try {
          await c.initialize();
          _log('initialized, preview size ${c.value.previewSize}');
          final x = await c.takePicture();
          _log('plugin returned temp file path: ${x.path}');
          final f = File(x.path);
          final bytes = await f.readAsBytes();
          _log('read ${bytes.length} bytes into memory');
          try {
            final info = parseJpegSof(Uint8List.fromList(bytes));
            _log('CAPTURED IMAGE (from JPEG SOF): ${info.width} x ${info.height} px, ${bytes.length} bytes, $info');
          } catch (e) {
            _log('could not parse JPEG SOF: $e');
          }
          try {
            await f.delete();
          } catch (e) {
            _log('delete threw: $e');
          }
          _log('temp file deleted: ${!await f.exists()}');
          _log('Now run tool/count_gallery.sh before/after to check MediaStore.');
        } finally {
          await c.dispose();
        }
      });

  @override
  Widget build(BuildContext context) {
    Widget big(String label, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: SizedBox(
            height: 64,
            width: double.infinity,
            child: FilledButton(onPressed: _busy ? null : onTap, child: Text(label, style: const TextStyle(fontSize: 20))),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('dockeeper spike (1B checks)')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              big('Biometric: create store', _bioCreate),
              big('Biometric: read', _bioRead),
              big('Biometric: delete store', _bioDelete),
              big('Camera: capture', _cameraCapture),
              const Divider(),
              Expanded(
                child: SingleChildScrollView(
                  reverse: true,
                  child: SelectableText(_lines.join('\n'), style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

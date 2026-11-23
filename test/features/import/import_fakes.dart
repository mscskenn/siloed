// Shared fakes for the import and session-wiring tests: a processing queue
// that records instead of processing, and a vault whose blob store can be
// told to fail.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/ai/cleanup_engine.dart';
import 'package:dockeeper/ai/edge_detector.dart';
import 'package:dockeeper/ai/ocr_service.dart';
import 'package:dockeeper/ai/processing_queue.dart';
import 'package:dockeeper/core/vault/vault.dart';
import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/features/import/file_picker_port.dart';
import 'package:dockeeper/features/import/picker_cache.dart';

class _NoEdges implements EdgeDetector {
  @override
  Future<EdgeDetection> detect(Uint8List imageBytes) =>
      throw UnimplementedError('the AI parts are not used in these tests');

  @override
  Future<void> dispose() async {}
}

class _NoOcr implements OcrService {
  @override
  Future<OcrResult> readImage(Uint8List imageBytes) =>
      throw UnimplementedError('the AI parts are not used in these tests');

  @override
  Future<OcrResult> readPdf(Uint8List pdfBytes) =>
      throw UnimplementedError('the AI parts are not used in these tests');

  @override
  Future<void> dispose() async {}
}

/// A real [ProcessingQueue] object whose jobs do nothing: [enqueue] only
/// records the id, and [close] records its calls in [events].
class RecordingQueue extends ProcessingQueue {
  RecordingQueue(Vault vault, DocumentRepository docs, {List<String>? events})
      : events = events ?? <String>[],
        super(
          vault: vault,
          docs: docs,
          edges: _NoEdges(),
          cleanup: CleanupEngine(),
          ocr: _NoOcr(),
        );

  final List<String> events;
  final List<String> enqueued = [];

  /// When set, [close] waits for it (so a test can look at the state while
  /// the queue is still closing).
  Future<void>? closeGate;

  @override
  void enqueue(String documentId) {
    enqueued.add(documentId);
    events.add('enqueue $documentId');
  }

  @override
  Future<void> close() async {
    events.add('close start');
    await closeGate;
    await super.close();
    events.add('close end');
  }
}

/// Fails the [failOnPut]-th call of [put] (1-based) with a [FileSystemException].
class FlakyBlobStore extends BlobStore {
  FlakyBlobStore(super.dir, super.key, {this.failOnPut});

  final int? failOnPut;
  int puts = 0;

  @override
  Future<String> put(Uint8List plaintext) {
    puts++;
    if (puts == failOnPut) {
      throw const FileSystemException('disk full (test)');
    }
    return super.put(plaintext);
  }
}

/// A vault with the records of [inner] and a [FlakyBlobStore] over the same
/// blob folder.
class FlakyVault implements Vault {
  FlakyVault(this.inner, Directory blobsDir, SecretKey key, {int? failOnPut})
      : blobs = FlakyBlobStore(blobsDir, key, failOnPut: failOnPut);

  final Vault inner;

  @override
  final FlakyBlobStore blobs;

  @override
  String get deviceId => inner.deviceId;

  @override
  RecordStore get records => inner.records;

  @override
  Future<int> deleteOrphanBlobs(Set<String> referencedIds,
          {required Duration minAge}) =>
      inner.deleteOrphanBlobs(referencedIds, minAge: minAge);
}
/// Writes picked files where the plugin would: `<cache>/file_picker/<n>/<name>`.
class FakePicker implements FilePickerPort {
  FakePicker(this.cache);

  final Directory cache;
  List<(String, Uint8List)>? next;
  Object? failWith;
  int cleared = 0;
  bool openedInsideExternal = false;
  bool Function()? insideExternal;
  int _n = 0;

  @override
  Future<List<PickedPath>?> pickFiles() async {
    if (insideExternal?.call() ?? false) openedInsideExternal = true;
    if (failWith != null) throw failWith!;
    final files = next;
    if (files == null) return null;
    final out = <PickedPath>[];
    for (final (name, bytes) in files) {
      final dir = Directory(
        '${pickerCacheDir(cache).path}${Platform.pathSeparator}${++_n}',
      )..createSync(recursive: true);
      final f = File('${dir.path}${Platform.pathSeparator}$name')
        ..writeAsBytesSync(bytes);
      out.add(PickedPath(path: f.path, name: name, size: bytes.length));
    }
    return out;
  }

  @override
  Future<void> clearTemporaryFiles() async => cleared++;
}


/// A blob store whose FIRST [put] pauses at the gate (after signalling that
/// it started), so a test can lock while a document is in flight.
class GatedBlobStore extends BlobStore {
  GatedBlobStore(super.dir, super.key, this.firstPutEntered, this.gate);

  final Completer<void> firstPutEntered;
  final Completer<void> gate;
  int puts = 0;

  @override
  Future<String> put(Uint8List plaintext) async {
    puts++;
    if (puts == 1) {
      firstPutEntered.complete();
      await gate.future;
    }
    return super.put(plaintext);
  }
}

/// A vault with the records of [inner] and a [GatedBlobStore].
class GatedVault implements Vault {
  GatedVault(this.inner, Directory blobsDir, SecretKey key)
      : firstPutEntered = Completer<void>(),
        gate = Completer<void>() {
    blobs = GatedBlobStore(blobsDir, key, firstPutEntered, gate);
  }

  final Vault inner;
  final Completer<void> firstPutEntered;
  final Completer<void> gate;

  @override
  late final GatedBlobStore blobs;

  int get puts => blobs.puts;

  @override
  String get deviceId => inner.deviceId;

  @override
  RecordStore get records => inner.records;

  @override
  Future<int> deleteOrphanBlobs(Set<String> referencedIds,
          {required Duration minAge}) =>
      inner.deleteOrphanBlobs(referencedIds, minAge: minAge);
}

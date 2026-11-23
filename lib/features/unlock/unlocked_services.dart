import '../../ai/cleanup_engine.dart';
import '../../ai/edge_detector.dart';
import '../../ai/ocr_service.dart';
import '../../ai/processing_queue.dart';
import '../../core/vault/vault.dart';
import '../../domain/document_repository.dart';
import '../import/import_service.dart';

/// Makes the processing queue for an opened vault. Tests pass a factory with
/// fakes for the AI parts.
typedef QueueFactory =
    ProcessingQueue Function(Vault vault, DocumentRepository docs);

/// The real queue: DocAligner edges, the OpenCV cleanup and ML Kit text
/// reading. Each part loads its model only when it is first used.
ProcessingQueue productionQueue(Vault vault, DocumentRepository docs) =>
    ProcessingQueue(
      vault: vault,
      docs: docs,
      edges: DocAlignerEdgeDetector(),
      cleanup: CleanupEngine(),
      ocr: MlKitOcrService(),
    );

/// Makes an edge detector for one capture flow. Each flow makes its own and
/// disposes it when it ends (the model session is about 83 MB). Tests pass a
/// factory with a fake.
typedef EdgeDetectorFactory = EdgeDetector Function();

EdgeDetector productionEdgeDetector() => DocAlignerEdgeDetector();

/// What exists only while the vault is unlocked: the one shared document
/// repository, the one processing queue and the importer. Created by the
/// session after unlock, closed (queue first) before the key is released.
class UnlockedServices {
  UnlockedServices._(
    this.docs,
    this.queue,
    this.importer,
    this.newEdgeDetector,
  );

  factory UnlockedServices.create(
    Vault vault, {
    required QueueFactory queueFactory,
    required int Function() nowMs,
    EdgeDetectorFactory? edgeDetectorFactory,
  }) {
    final docs = DocumentRepository(vault, nowMs: nowMs);
    final queue = queueFactory(vault, docs);
    return UnlockedServices._(
      docs,
      queue,
      ImportService(vault, docs, queue, nowMs: nowMs),
      edgeDetectorFactory ?? productionEdgeDetector,
    );
  }

  final DocumentRepository docs;
  final ProcessingQueue queue;
  final ImportService importer;

  /// Makes the detector a capture flow uses to propose corners for each shot.
  final EdgeDetectorFactory newEdgeDetector;

  /// Ends the services before the key is released: the importer first (no new
  /// document or blob; waits for the one in flight, which may still enqueue),
  /// then the queue. The importer's end is awaited even if it fails.
  Future<void> close() async {
    try {
      await importer.close();
    } finally {
      await queue.close();
    }
  }

  /// Queues every document that is not in the trash and has an image or PDF
  /// page with no thumbnail and no recorded error (work a lock or a crash cut
  /// short).
  Future<void> enqueueUnprocessed() async {
    for (final d in await docs.loadAll()) {
      if (d.isTrashed) continue;
      final needsWork = d.pages.any(
        (p) =>
            p.thumbBlobId == null &&
            p.processingError == null &&
            _isProcessable(p.originalMime),
      );
      if (needsWork) queue.enqueue(d.id);
    }
  }

  static bool _isProcessable(String mime) => switch (mime.toLowerCase()) {
    'image/jpeg' ||
    'image/png' ||
    'image/heic' ||
    'image/heif' ||
    'application/pdf' => true,
    _ => false,
  };
}

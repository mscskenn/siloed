import 'mlsd.dart';

/// Result of the document-edge pipeline for one image, in source pixels.
class Detection {
  Detection({
    required this.quad,
    required this.confidence,
    required this.usedFallback,
    required this.candidate,
    required this.candidateScore,
    required this.squareCount,
    required this.mergedCount,
  });

  /// x0,y0 .. x3,y3 (TL, TR, BR, BL) in source pixels. Full frame when
  /// [usedFallback].
  final List<double> quad;

  /// 0..1. The best square's raw overlap (cover / perimeter): how much of
  /// its outline is backed by detected line segments. 0 when no square.
  final double confidence;
  final bool usedFallback;

  /// The best square even when it was rejected by the threshold (for the
  /// report), in source pixels; null when there was no square at all.
  final List<double>? candidate;
  final double? candidateScore;
  final int squareCount;
  final int mergedCount;

  Map<String, Object?> toJson() => {
        'quad': quad,
        'confidence': confidence,
        'usedFallback': usedFallback,
        'candidate': candidate,
        'candidateScore': candidateScore,
        'squareCount': squareCount,
        'mergedCount': mergedCount,
      };
}

List<double> fullFrame(double w, double h) => [0, 0, w, 0, w, h, 0, h];

/// Segments (map coordinates) -> document quad in source pixels.
///
/// Scaling back to source pixels is the official one:
/// `x * 2 / input * srcW`, `y * 2 / input * srcH`.
Detection detectQuad(
  List<Seg> segments, {
  required int inputSize,
  required double srcW,
  required double srcH,
  required MlsdParams params,
  required double confidenceThreshold,
  bool faithfulCenter = true,
}) {
  final r = predSquares(segments, inputSize: inputSize, params: params, faithfulCenter: faithfulCenter);
  if (r.squares.isEmpty) {
    return Detection(
        quad: fullFrame(srcW, srcH),
        confidence: 0.0,
        usedFallback: true,
        candidate: null,
        candidateScore: null,
        squareCount: 0,
        mergedCount: r.merged.length);
  }
  final best = r.squares.first;
  final q = <double>[
    for (var k = 0; k < 4; k++) ...[
      best.corners[2 * k] * 2 / inputSize * srcW,
      best.corners[2 * k + 1] * 2 / inputSize * srcH,
    ]
  ];
  final conf = best.overlapRaw.clamp(0.0, 1.0).toDouble();
  final fallback = conf < confidenceThreshold;
  return Detection(
      quad: fallback ? fullFrame(srcW, srcH) : q,
      confidence: conf,
      usedFallback: fallback,
      candidate: q,
      candidateScore: best.score,
      squareCount: r.squares.length,
      mergedCount: r.merged.length);
}

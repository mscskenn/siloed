import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai/processing_queue.dart' show isConvexQuadInOrder;
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';

/// Room kept around the photo so each circle (13 radius plus its 2 dp ring)
/// is always fully visible, also when a corner is on the photo's edge.
const double _photoInset = 15;

/// Side of a handle's touch area (handoff 6: 48 x 48).
const double _handleTouch = 48;

/// The photo, the outline of the four corners and the four draggable circles
/// (handoff section 6, "Check corners").
///
/// Everything here is in the SHOWN frame: [imageSize] is the size of the
/// photo as it looks (upright, then turned [quarterTurns] x 90 degrees
/// clockwise), [corners] are 8 numbers (x,y for TL,TR,BR,BL as seen) in pixels
/// of that frame. [image] is always the UPRIGHT picture; it is drawn turned
/// here, so nothing is re-encoded. The widget holds no corner state: a drag asks the parent
/// through [onChanged] and the parent passes the new [corners] back.
///
/// A drag moves only its own corner, keeps it inside the image, and is not
/// applied at all when the four corners would no longer be a convex quad in
/// order (so what the parent holds is always a quad the cleanup can use).
class CornerEditor extends StatelessWidget {
  const CornerEditor({
    super.key,
    required this.image,
    required this.imageSize,
    required this.corners,
    required this.onChanged,
    this.height = 390,
    this.quarterTurns = 0,
  });

  /// The upright photo (before any turn).
  final ImageProvider image;

  /// Size of the shown (turned) frame, in the pixels [corners] use.
  final Size imageSize;

  /// Clockwise quarter turns (0..3) the page is shown turned.
  final int quarterTurns;

  final List<double> corners;
  final ValueChanged<List<double>> onChanged;

  /// Height of the photo area (about 390 in the design).
  final double height;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final labels = [
      l10n.moveCornerTL,
      l10n.moveCornerTR,
      l10n.moveCornerBR,
      l10n.moveCornerBL,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final areaW = constraints.maxWidth;
        final avail = Size(
          math.max(1, areaW - 2 * _photoInset),
          math.max(1, height - 2 * _photoInset),
        );
        final scale = math.min(
          avail.width / imageSize.width,
          avail.height / imageSize.height,
        );
        final photoW = imageSize.width * scale;
        final photoH = imageSize.height * scale;
        final origin = Offset((areaW - photoW) / 2, (height - photoH) / 2);

        Offset toArea(int i) => Offset(
          origin.dx + corners[i * 2] * scale,
          origin.dy + corners[i * 2 + 1] * scale,
        );

        return SizedBox(
          key: const ValueKey('corner-area'),
          width: areaW,
          height: height,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: ColoredBox(
              color: AppColors.cameraTable,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: origin.dx,
                    top: origin.dy,
                    width: photoW,
                    height: photoH,
                    child: ExcludeSemantics(
                      child: _turned(
                        Image(
                          image: image,
                          fit: BoxFit.fill,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _OutlinePainter([
                          for (var i = 0; i < 4; i++) toArea(i),
                        ]),
                      ),
                    ),
                  ),
                  for (var i = 0; i < 4; i++)
                    _handle(
                      index: i,
                      label: labels[i],
                      at: toArea(i),
                      areaSize: Size(areaW, height),
                      scale: scale,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _turned(Widget picture) => quarterTurns % 4 == 0
      ? picture
      : RotatedBox(quarterTurns: quarterTurns % 4, child: picture);

  Widget _handle({
    required int index,
    required String label,
    required Offset at,
    required Size areaSize,
    required double scale,
  }) {
    // The touch box is centred on the corner, but kept inside the area (a
    // box sticking out of its parent cannot be hit).
    final left = (at.dx - _handleTouch / 2).clamp(0.0, areaSize.width - _handleTouch);
    final top = (at.dy - _handleTouch / 2).clamp(0.0, areaSize.height - _handleTouch);
    return Positioned(
      left: left,
      top: top,
      width: _handleTouch,
      height: _handleTouch,
      child: _Handle(
        key: ValueKey('corner-handle-$index'),
        label: label,
        circleOffset: Offset(at.dx - left - 13, at.dy - top - 13),
        corner: Offset(corners[index * 2], corners[index * 2 + 1]),
        scale: scale,
        onMove: (p) => _tryMove(index, p),
      ),
    );
  }

  /// Applies a move of corner [index] to [p] (upright pixels): clamped to the
  /// image, and only when the result is a valid quad.
  void _tryMove(int index, Offset p) {
    final x = p.dx.clamp(0.0, imageSize.width);
    final y = p.dy.clamp(0.0, imageSize.height);
    final next = List<double>.of(corners);
    next[index * 2] = x;
    next[index * 2 + 1] = y;
    if (!isConvexQuadInOrder(next)) return;
    if (next[index * 2] == corners[index * 2] &&
        next[index * 2 + 1] == corners[index * 2 + 1]) {
      return;
    }
    onChanged(next);
  }
}

/// One draggable circle. The 48 dp box claims every touch on it at once (an
/// eager recogniser), so the screen's scrolling never takes the drag over, and
/// follows the finger with raw pointer events. The corner moves by the
/// distance the finger has moved since it touched down (no jump to the
/// fingertip).
class _Handle extends StatefulWidget {
  const _Handle({
    super.key,
    required this.label,
    required this.circleOffset,
    required this.corner,
    required this.scale,
    required this.onMove,
  });

  final String label;

  /// Where the circle's top-left is inside the 48 dp box.
  final Offset circleOffset;

  /// The corner now, in upright pixels.
  final Offset corner;

  /// Screen dp per upright pixel.
  final double scale;

  final void Function(Offset uprightPixels) onMove;

  @override
  State<_Handle> createState() => _HandleState();
}

class _HandleState extends State<_Handle> {
  int? _pointer;
  late Offset _startGlobal;
  late Offset _startCorner;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.label,
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          EagerGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                EagerGestureRecognizer.new,
                (_) {},
              ),
        },
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            if (_pointer != null) return;
            _pointer = e.pointer;
            _startGlobal = e.position;
            _startCorner = widget.corner;
          },
          onPointerMove: (e) {
            if (e.pointer != _pointer) return;
            widget.onMove(
              _startCorner + (e.position - _startGlobal) / widget.scale,
            );
          },
          onPointerUp: (e) {
            if (e.pointer == _pointer) _pointer = null;
          },
          onPointerCancel: (e) {
            if (e.pointer == _pointer) _pointer = null;
          },
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: widget.circleOffset.dx,
                top: widget.circleOffset.dy,
                child: const _HandleCircle(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 26 dp white circle with a 4 dp green border, an outer 2 dp white ring and a
/// soft shadow (handoff 6.3).
class _HandleCircle extends StatelessWidget {
  const _HandleCircle();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.fromBorderSide(
          BorderSide(color: AppColors.green, width: 4),
        ),
        boxShadow: [
          BoxShadow(color: Colors.white, spreadRadius: 2),
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
    );
  }
}

class _OutlinePainter extends CustomPainter {
  _OutlinePainter(this.points);

  final List<Offset> points;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(points[0].dx, points[0].dy);
    for (var i = 1; i < 4; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.cameraAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_OutlinePainter old) {
    for (var i = 0; i < 4; i++) {
      if (old.points[i] != points[i]) return true;
    }
    return false;
  }
}

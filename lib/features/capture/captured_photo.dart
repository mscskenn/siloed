import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../../ai/cleanup_engine.dart' show Corners, UnsupportedImageException;
import '../../ai/exif_orientation.dart' as exif;

/// Longest edge of the upright preview shown on the Check corners screen.
const int photoPreviewLongEdge = 1400;

/// One photo in memory, for the corner editor.
///
/// Two frames are in play. The STORED frame is how the JPEG's pixels are laid
/// out; the corners the cleanup engine and the database use live there. The
/// UPRIGHT frame is how the photo looks (EXIF orientation applied); the corner
/// editor works there, so the circles sit on what the person sees.
///
/// The upright picture is made here with OpenCV (which applies the EXIF
/// orientation) and handed to the screen as a plain JPEG with no orientation
/// tag, so what is shown never depends on how the image codec treats EXIF. It
/// is a preview only: the original bytes are never changed.
class CapturedPhoto {
  CapturedPhoto._({
    required this.bytes,
    required this.storedWidth,
    required this.storedHeight,
    required this.orientation,
    required this.preview,
  });

  /// The photo exactly as the camera (or the file) made it.
  final Uint8List bytes;
  final int storedWidth;
  final int storedHeight;

  /// EXIF orientation 1..8 (1 when the photo has none).
  final int orientation;

  /// Upright JPEG, at most [photoPreviewLongEdge] on its long side.
  final Uint8List preview;

  /// Reads the header, makes the upright preview. Throws
  /// [UnsupportedImageException] when [bytes] is not a JPEG or PNG that can be
  /// decoded.
  static Future<CapturedPhoto> open(Uint8List bytes) async {
    final size = exif.readImageSize(bytes);
    if (size == null) {
      throw const UnsupportedImageException('Not a JPEG or PNG image');
    }
    final orientation = exif.readExifOrientation(bytes);
    final preview = await uprightPreview(bytes);
    return CapturedPhoto._(
      bytes: bytes,
      storedWidth: size.width,
      storedHeight: size.height,
      orientation: orientation,
      preview: preview,
    );
  }

  /// Size of the upright frame, in stored pixels.
  Size get displaySize => displaySizeFor(0);

  /// The whole photo as four corners in the upright frame (TL,TR,BR,BL).
  List<double> get fullFrameUpright => fullFrameFor(0);

  /// Stored-frame corners (pixels) to upright-frame corners (pixels), in the
  /// order seen on screen.
  List<double> storedToUpright(List<double> storedXy) => storedToShown(storedXy, 0);

  /// Upright-frame corners back to stored-frame corners (pixels), in stored
  /// TL,TR,BR,BL order.
  List<double> uprightToStored(List<double> uprightXy) => shownToStored(uprightXy, 0);

  /// Upright-frame corners as [Corners] in stored pixels (for the cleanup
  /// engine and the queue).
  Corners uprightToStoredCorners(List<double> uprightXy) => shownToStoredCorners(uprightXy, 0);

  /// Upright-frame corners as the 8 numbers in 0..1 of the stored frame that
  /// `DocPage.corners` keeps.
  List<double> uprightToNormalizedStored(List<double> uprightXy) =>
      shownToNormalizedStored(uprightXy, 0);

  // ---- the SHOWN frame: upright, then turned [q] x 90 degrees clockwise ----
  //
  // The person can turn a page on Check corners (Task 18d-2). The frame they
  // then look at is the EXIF orientation followed by q clockwise quarter turns,
  // which is again an orientation 1..8, so the same maps serve. q = 0 is the
  // upright frame above. Corners stay in the STORED frame whatever the turn.

  int _shownOrientation(int q) => exif.turnedOrientation(orientation, q);

  /// Size of the frame shown after [q] clockwise quarter turns, in stored pixels.
  Size displaySizeFor(int q) {
    final (w, h) = exif.displaySize(
      storedWidth.toDouble(),
      storedHeight.toDouble(),
      _shownOrientation(q),
    );
    return Size(w, h);
  }

  /// The whole photo as four corners of the shown frame (TL,TR,BR,BL).
  List<double> fullFrameFor(int q) {
    final s = displaySizeFor(q);
    return [0, 0, s.width, 0, s.width, s.height, 0, s.height];
  }

  /// Stored-frame corners (pixels) to shown-frame corners (pixels), in the
  /// order seen on screen.
  List<double> storedToShown(List<double> storedXy, int q) => exif.cornersStoredToDisplay(
    storedXy,
    storedWidth.toDouble(),
    storedHeight.toDouble(),
    _shownOrientation(q),
  );

  /// Shown-frame corners back to stored-frame corners (pixels), in stored
  /// TL,TR,BR,BL order.
  List<double> shownToStored(List<double> shownXy, int q) => exif.cornersDisplayToStored(
    shownXy,
    storedWidth.toDouble(),
    storedHeight.toDouble(),
    _shownOrientation(q),
  );

  /// Shown-frame corners as the 8 numbers in 0..1 of the stored frame.
  List<double> shownToNormalizedStored(List<double> shownXy, int q) =>
      shownToStoredCorners(shownXy, q).toNormalized(storedWidth, storedHeight);

  /// Shown-frame corners as [Corners] in stored pixels.
  Corners shownToStoredCorners(List<double> shownXy, int q) =>
      Corners(shownToStored(shownXy, q));
}


/// An upright JPEG made in memory from a JPEG or PNG: the EXIF orientation is
/// applied here (the result has no orientation tag) and the long side is at
/// most [longEdge] pixels. Never shown through Flutter's own EXIF handling
/// (spike row 19). A preview only: the original bytes are never changed and
/// nothing is written anywhere. Runs in a short-lived isolate. Throws
/// [UnsupportedImageException] when the bytes cannot be decoded.
Future<Uint8List> uprightPreview(
  Uint8List bytes, {
  int longEdge = photoPreviewLongEdge,
}) async {
  final orientation = exif.readExifOrientation(bytes);
  final out = await Isolate.run(() => _makePreview(bytes, orientation, longEdge));
  if (out == null) {
    throw const UnsupportedImageException('The photo could not be decoded');
  }
  return out;
}

/// Decodes (OpenCV applies the EXIF orientation), shrinks and re-encodes.
/// Null when the bytes cannot be decoded.
Uint8List? _makePreview(Uint8List bytes, int orientation, int longEdge) {
  // Stored frame first, then the SAME orientation step the cleanup engine uses.
  final src = cv.imdecode(bytes, cv.IMREAD_COLOR | cv.IMREAD_IGNORE_ORIENTATION);
  if (src.isEmpty) {
    src.dispose();
    return null;
  }
  cv.Mat? upright;
  cv.Mat? small;
  final params = cv.VecI32.fromList([cv.IMWRITE_JPEG_QUALITY, 85]);
  try {
    upright = exif.applyExifOrientation(src, orientation);
    var m = upright;
    final long = math.max(upright.cols, upright.rows);
    if (long > longEdge) {
      final s = longEdge / long;
      small = cv.resize(
        upright,
        (math.max(1, (upright.cols * s).round()), math.max(1, (upright.rows * s).round())),
        interpolation: cv.INTER_AREA,
      );
      m = small;
    }
    final (ok, out) = cv.imencode('.jpg', m, params: params);
    return ok ? Uint8List.fromList(out) : null;
  } finally {
    params.dispose();
    small?.dispose();
    if (upright != null && !identical(upright, src)) upright.dispose();
    src.dispose();
  }
}

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../library/thumbnail_cache.dart';

/// The small page picture of the Pages and Trash screens (46 x 58, radius 6):
/// the decrypted thumbnail, read in memory through the screen's own [cache],
/// or an icon tile while there is none. The icon is decoration only; the text
/// next to it says what the row is.
class MiniThumbnail extends StatefulWidget {
  const MiniThumbnail({
    super.key,
    required this.blobId,
    required this.cache,
    required this.read,
  });

  /// The thumbnail blob, or null when the page has none yet.
  final String? blobId;
  final ThumbnailCache cache;

  /// Decrypts [blobId] (null when it cannot, e.g. after a lock).
  final Future<Uint8List?> Function(String blobId) read;

  @override
  State<MiniThumbnail> createState() => _MiniThumbnailState();
}

class _MiniThumbnailState extends State<MiniThumbnail> {
  Uint8List? _bytes;
  String? _blobId;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(MiniThumbnail old) {
    super.didUpdateWidget(old);
    if (old.blobId != widget.blobId) _start();
  }

  void _start() {
    final id = widget.blobId;
    _blobId = id;
    _bytes = id == null ? null : widget.cache.peek(id);
    if (id == null || _bytes != null) return;
    widget.cache.get(id, () => widget.read(id)).then((bytes) {
      if (!mounted || _blobId != id) return;
      setState(() => _bytes = bytes);
    });
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    return Container(
      width: 46,
      height: 58,
      decoration: BoxDecoration(
        color: AppColors.thumbPaper,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.thumbBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: bytes != null
          ? Image.memory(
              bytes,
              fit: BoxFit.cover,
              cacheWidth: 138,
              gaplessPlayback: true,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) =>
                  const _Tile(Icons.image_not_supported_outlined),
            )
          : _Tile(
              widget.blobId == null
                  ? Icons.hourglass_empty_rounded
                  : Icons.image_outlined,
            ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => Center(
    child: ExcludeSemantics(
      child: Icon(icon, size: 22, color: AppColors.inkMuted),
    ),
  );
}

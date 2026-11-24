import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../import/import_service.dart' show isImageMime;
import 'library_format.dart';

/// The picture of a card for [blobId], or null when it is not there.
typedef ThumbnailLoader = Future<Uint8List?> Function(String blobId);
typedef ThumbnailPeek = Uint8List? Function(String blobId);

/// One document in the library grid (handoff 6.4.6): thumbnail 112 tall, the
/// source name, the date in the active basis and the total; a "Needs
/// checking" badge over the picture when a page's corners should be checked.
class DocCard extends StatefulWidget {
  const DocCard({
    super.key,
    required this.doc,
    required this.basis,
    required this.peekThumbnail,
    required this.loadThumbnail,
    required this.onTap,
  });

  final KeeperDocument doc;
  final DateBasis basis;
  final ThumbnailPeek peekThumbnail;
  final ThumbnailLoader loadThumbnail;
  final VoidCallback onTap;

  /// True when any page asks for its corners to be checked.
  static bool needsChecking(KeeperDocument d) =>
      d.pages.any((p) => p.needsCornerCheck);

  @override
  State<DocCard> createState() => _DocCardState();
}

class _DocCardState extends State<DocCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final d = widget.doc;
    final name = d.source.trim().isEmpty ? l10n.unnamedSource : d.source;
    final date = cardDate(locale, d, widget.basis);
    final total = formatTotal(d.total);
    final isPhotoDoc =
        d.pages.isNotEmpty && d.pages.every((p) => isImageMime(p.originalMime));
    final int? pageTotal = isPhotoDoc
        ? d.pages.length
        : (d.pdfPageCount != null && d.pdfPageCount! > 0
              ? d.pdfPageCount
              : null);
    final pagesText = pageTotal != null ? l10n.pageCount(pageTotal) : null;
    final needs = DocCard.needsChecking(d);
    final spoken = [
      name,
      date,
      ?total,
      ?pagesText,
      if (needs) l10n.needsChecking,
    ].join(', ');

    return Semantics(
      button: true,
      container: true,
      label: spoken,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: _pressed ? AppColors.green : AppColors.border,
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          onHighlightChanged: (v) => setState(() => _pressed = v),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  children: [
                    _Thumb(
                      page: d.pages.isEmpty ? null : d.pages.first,
                      peek: widget.peekThumbnail,
                      load: widget.loadThumbnail,
                    ),
                    if (needs)
                      Positioned(
                        left: 6,
                        top: 6,
                        right: 6,
                        // Shrinks to short text, wraps when wider than the
                        // picture, so the words are never cut off.
                        child: Align(
                          alignment: AlignmentDirectional.topStart,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.warnBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              child: Text(
                                l10n.needsChecking,
                                style: AppText.small.copyWith(
                                  color: AppColors.warnInk,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  name,
                  style: AppText.cardTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(date, style: AppText.caption),
                if (total != null) ...[
                  const SizedBox(height: 4),
                  Text(total, style: AppText.caption),
                ],
                if (pagesText != null) ...[
                  const SizedBox(height: 4),
                  Text(pagesText, style: AppText.caption),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The 112 dp picture area: the decrypted thumbnail (cover fit) or a tile
/// that says in words why there is none.
class _Thumb extends StatefulWidget {
  const _Thumb({required this.page, required this.peek, required this.load});

  final DocPage? page;
  final ThumbnailPeek peek;
  final ThumbnailLoader load;

  @override
  State<_Thumb> createState() => _ThumbState();
}

class _ThumbState extends State<_Thumb> {
  Uint8List? _bytes;
  String? _blobId;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(_Thumb old) {
    super.didUpdateWidget(old);
    if (old.page?.thumbBlobId != widget.page?.thumbBlobId) _start();
  }

  void _start() {
    final id = widget.page?.thumbBlobId;
    _blobId = id;
    _failed = false;
    _bytes = id == null ? null : widget.peek(id);
    if (id == null || _bytes != null) return;
    widget.load(id).then((bytes) {
      if (!mounted || _blobId != id) return;
      setState(() {
        _bytes = bytes;
        _failed = bytes == null;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    return Container(
      height: 112,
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
              // Decode at about the size shown, so 200 cached pictures stay
              // small in memory.
              cacheWidth: 360,
              gaplessPlayback: true,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => _tile(context, failed: true),
            )
          : _tile(context, failed: _failed),
    );
  }

  Widget _tile(BuildContext context, {required bool failed}) {
    final l10n = AppLocalizations.of(context);
    final page = widget.page;
    final mime = page?.originalMime.toLowerCase() ?? '';
    final (IconData icon, String words) = failed
        ? (Icons.image_not_supported_outlined, l10n.placeholderNoPreview)
        : mime == 'application/pdf'
        ? (Icons.picture_as_pdf_outlined, l10n.placeholderPdf)
        : mime.startsWith('image/')
        ? page?.processingError != null
              ? (Icons.image_not_supported_outlined, l10n.placeholderNoPreview)
              : (Icons.hourglass_empty_rounded, l10n.placeholderPreparing)
        : (Icons.insert_drive_file_outlined, l10n.placeholderFile);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 28, color: AppColors.inkMuted),
            const SizedBox(height: 4),
            Text(
              words,
              style: AppText.small.copyWith(color: AppColors.inkMuted),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

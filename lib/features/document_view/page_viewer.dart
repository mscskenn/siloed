import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/plain_text_button.dart';
import 'page_pictures.dart';

/// The caption under the page viewer: "Page 1 of 2 · swipe for the next page"
/// on every page but the last, "Page 2 of 2" on the last, "1 page" for one.
String pageCaption(AppLocalizations l10n, int index, int count) {
  if (count <= 1) return l10n.onePage;
  if (index >= count - 1) return l10n.pageXofY(index + 1, count);
  return l10n.swipeNext(index + 1, count);
}

/// Height of the page box in the document view (John, 2026-11-24: 270 -> 360).
const double pageBoxHeight = 360;

/// The 360 dp swiping box of the document view (handoff 6.7.2.2): the pages
/// side by side, a tap opens the full-screen view. Pinch to zoom lives in the
/// full-screen view only (a pinch inside a swiping box fights the swipe).
class PageViewer extends StatelessWidget {
  const PageViewer({
    super.key,
    required this.pictures,
    required this.doc,
    required this.pageCount,
    required this.original,
    required this.controller,
    required this.index,
    required this.onIndexChanged,
    required this.onOpenFullScreen,
  });

  final PagePictures pictures;
  final KeeperDocument doc;

  /// Pages to swipe through: the document's pages, or the PDF's own pages.
  final int pageCount;

  /// Show the original photo instead of the cleaned copy (image documents).
  final bool original;
  final PageController controller;

  /// The page shown now (0-based), for the caption.
  final int index;
  final ValueChanged<int> onIndexChanged;
  final VoidCallback onOpenFullScreen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final caption = pageCaption(l10n, index, pageCount);
    final showsOriginal = original && documentKind(doc) == DocumentKind.images;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Semantics(
          button: true,
          container: true,
          label: '$caption. ${l10n.openFullScreen}',
          onTap: onOpenFullScreen,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onOpenFullScreen,
            child: Container(
              height: pageBoxHeight,
              width: double.infinity,
              decoration: BoxDecoration(
                color: showsOriginal
                    ? AppColors.cameraTable
                    : AppColors.viewerPaper,
                borderRadius: BorderRadius.circular(12),
              ),
              clipBehavior: Clip.antiAlias,
              child: LayoutBuilder(
                builder: (context, box) => PageView.builder(
                  controller: controller,
                  itemCount: pageCount,
                  onPageChanged: onIndexChanged,
                  itemBuilder: (context, i) => PageSlotView(
                    key: ValueKey('slot-$i'),
                    pictures: pictures,
                    doc: doc,
                    slot: i,
                    original: original,
                    boxWidth: box.maxWidth,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: Text(
            caption,
            style: AppText.caption,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

enum _Message { preparing, processFailed, noPreview, pdfUnreadable, file }

/// One page of the viewer: what the document shows for slot [slot].
///
/// An image page shows its cleaned copy (decrypted in memory) or an upright
/// preview of its original; a PDF slot is a page of the PDF drawn from memory;
/// another kind of file is a tile. Decoded pictures are given back when the
/// widget goes away or the blob behind it changes.
class PageSlotView extends StatefulWidget {
  const PageSlotView({
    super.key,
    required this.pictures,
    required this.doc,
    required this.slot,
    required this.original,
    this.full = false,
    this.boxWidth,
  });

  final PagePictures pictures;
  final KeeperDocument doc;
  final int slot;
  final bool original;

  /// Full screen: biggest sizes, no down-sizing when decoding.
  final bool full;

  /// Width of the box, to decode no bigger than needed (not full screen).
  final double? boxWidth;

  @override
  State<PageSlotView> createState() => _PageSlotViewState();
}

class _PageSlotViewState extends State<PageSlotView> {
  Uint8List? _bytes;
  bool _bytesOriginal = false;
  ui.Image? _image;
  _Message? _message;
  bool _loading = true;
  int _run = 0;
  String _signature = '';

  ImageProvider? _provider;
  Uint8List? _providerBytes;
  int? _providerWidth;
  int? _providerHeight;

  DocumentKind get _kind => documentKind(widget.doc);

  DocPage? get _page {
    final pages = widget.doc.pages;
    return _kind == DocumentKind.images && widget.slot < pages.length
        ? pages[widget.slot]
        : null;
  }

  String _sign() {
    final d = widget.doc;
    final p = d.pages.isEmpty
        ? null
        : d.pages[_kind == DocumentKind.images
              ? widget.slot.clamp(0, d.pages.length - 1)
              : 0];
    return [
      _kind.name,
      widget.original,
      widget.full,
      widget.slot,
      p?.originalBlobId,
      p?.cleanedBlobId,
      p?.processingError != null,
    ].join('|');
  }

  @override
  void initState() {
    super.initState();
    _signature = _sign();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(PageSlotView old) {
    super.didUpdateWidget(old);
    final next = _sign();
    if (next != _signature) {
      _signature = next;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _run++;
    _forgetProvider();
    _image?.dispose();
    _image = null;
    super.dispose();
  }

  void _forgetProvider() {
    final p = _provider;
    _provider = null;
    _providerBytes = null;
    if (p != null) unawaited(p.evict());
  }

  void _show({
    Uint8List? bytes,
    bool bytesOriginal = false,
    ui.Image? image,
    _Message? message,
  }) {
    final oldImage = _image;
    if (!mounted) {
      image?.dispose();
      return;
    }
    setState(() {
      _bytes = bytes;
      _bytesOriginal = bytes != null && bytesOriginal;
      _image = image;
      _message = message;
      _loading = false;
    });
    if (!identical(oldImage, image)) oldImage?.dispose();
    if (bytes == null) _forgetProvider();
  }

  Future<void> _load() async {
    final run = ++_run;
    bool stale() => run != _run || !mounted;
    final pictures = widget.pictures;
    switch (_kind) {
      case DocumentKind.other:
        _show(message: _Message.file);
      case DocumentKind.images:
        final page = _page;
        if (page == null) {
          _show(message: _Message.noPreview);
          return;
        }
        if (widget.original) {
          final bytes = await pictures.originalPreview(page, full: widget.full);
          if (stale()) return;
          _show(
            bytes: bytes,
            bytesOriginal: true,
            message: bytes == null ? _Message.noPreview : null,
          );
        } else if (page.cleanedBlobId == null) {
          _show(
            message: page.processingError != null
                ? _Message.processFailed
                : _Message.preparing,
          );
        } else {
          final bytes = await pictures.cleaned(page.cleanedBlobId!);
          if (stale()) return;
          _show(
            bytes: bytes,
            bytesOriginal: false,
            message: bytes == null ? _Message.noPreview : null,
          );
        }
      case DocumentKind.pdf:
        try {
          final image = await pictures.renderPdfPage(
            widget.doc.pages.first.originalBlobId,
            widget.slot,
            full: widget.full,
          );
          if (stale()) {
            image.dispose();
            return;
          }
          _show(image: image);
        } catch (e) {
          debugPrint('Drawing the PDF page failed (${e.runtimeType})');
          if (stale()) return;
          _show(message: _Message.pdfUnreadable);
        }
    }
  }

  ImageProvider _providerFor(Uint8List bytes, int? cacheWidth, int? cacheHeight) {
    if (_provider == null ||
        !identical(_providerBytes, bytes) ||
        _providerWidth != cacheWidth ||
        _providerHeight != cacheHeight) {
      _forgetProvider();
      _providerBytes = bytes;
      _providerWidth = cacheWidth;
      _providerHeight = cacheHeight;
      _provider = ResizeImage.resizeIfNeeded(
        cacheWidth,
        cacheHeight,
        MemoryImage(bytes),
      );
    }
    return _provider!;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final bytes = _bytes;
    final image = _image;
    if (bytes != null) {
      final boxWidth = widget.boxWidth;
      final cache = widget.full || boxWidth == null
          ? null
          : (boxWidth * MediaQuery.devicePixelRatioOf(context)).round();
      // The ORIGINAL is shown turned like the cleaned copy (display only: the
      // preview bytes are the upright original, nothing is re-encoded). The
      // cleaned copy already has the turn in its pixels. Gate on _bytesOriginal
      // (not widget.original) so while switching modes asynchronously we never
      // apply the new mode's turn to the previous mode's bytes. For an odd turn
      // the picture's HEIGHT is what becomes the shown width.
      final turns = _bytesOriginal ? (_page?.quarterTurns ?? 0) % 4 : 0;
      final odd = turns.isOdd;
      final picture = Image(
        image: _providerFor(bytes, odd ? null : cache, odd ? cache : null),
        fit: BoxFit.contain,
        width: double.infinity,
        height: double.infinity,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => _tile(l10n, _Message.noPreview),
      );
      return turns == 0 ? picture : RotatedBox(quarterTurns: turns, child: picture);
    }
    if (image != null) {
      return ExcludeSemantics(
        child: RawImage(
          image: image,
          fit: BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
        ),
      );
    }
    final message = _message;
    if (message != null) return _tile(l10n, message);
    return _loading
        ? const Center(
            child: ExcludeSemantics(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: AppColors.green,
                ),
              ),
            ),
          )
        : const SizedBox.shrink();
  }

  Widget _tile(AppLocalizations l10n, _Message m) {
    final (IconData icon, String words, String? more) = switch (m) {
      _Message.preparing => (
        Icons.hourglass_empty_rounded,
        l10n.placeholderPreparing,
        null,
      ),
      _Message.processFailed => (
        Icons.image_not_supported_outlined,
        l10n.couldNotProcessPage,
        null,
      ),
      _Message.noPreview => (
        Icons.image_not_supported_outlined,
        l10n.placeholderNoPreview,
        null,
      ),
      _Message.pdfUnreadable => (
        Icons.picture_as_pdf_outlined,
        l10n.pdfUnreadable,
        null,
      ),
      _Message.file => (
        Icons.insert_drive_file_outlined,
        l10n.placeholderFile,
        l10n.placeholderNoPreview,
      ),
    };
    final onDark = widget.original && _kind == DocumentKind.images;
    final color = onDark ? AppColors.cameraInk : AppColors.inkMuted;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(child: Icon(icon, size: 44, color: color)),
            const SizedBox(height: 8),
            Text(
              words,
              style: AppText.body.copyWith(color: color),
              textAlign: TextAlign.center,
            ),
            if (more != null)
              Text(
                more,
                style: AppText.caption.copyWith(color: color),
                textAlign: TextAlign.center,
              ),
          ],
        ),
      ),
    );
  }
}

/// The full-screen page view (handoff 8.4): dark background, the page fitted
/// to the screen, "Close" top left, "Page 1 of 2" top right. Pinch to zoom
/// (1x to 5x); swiping between pages works at 1x only.
class FullScreenPages extends StatefulWidget {
  const FullScreenPages({
    super.key,
    required this.pictures,
    required this.doc,
    required this.pageCount,
    required this.original,
    required this.initialIndex,
  });

  final PagePictures pictures;
  final KeeperDocument doc;
  final int pageCount;
  final bool original;
  final int initialIndex;

  @override
  State<FullScreenPages> createState() => _FullScreenPagesState();
}

class _FullScreenPagesState extends State<FullScreenPages> {
  late final PageController _controller = PageController(
    initialPage: widget.initialIndex.clamp(0, widget.pageCount - 1),
  );
  late int _index = widget.initialIndex.clamp(0, widget.pageCount - 1);
  bool _zoomed = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: AppColors.cameraBg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
              child: Row(
                children: [
                  PlainTextButton(
                    label: l10n.close,
                    color: AppColors.cameraLink,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  Text(
                    l10n.pageXofY(_index + 1, widget.pageCount),
                    style: AppText.bodyStrong.copyWith(
                      fontSize: 16,
                      color: AppColors.cameraInk,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: widget.pageCount,
                physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
                onPageChanged: (i) => setState(() {
                  _index = i;
                  _zoomed = false;
                }),
                itemBuilder: (context, i) => _Zoomable(
                  key: ValueKey('zoom-$i'),
                  onZoomChanged: (z) {
                    if (z != _zoomed && i == _index) {
                      setState(() => _zoomed = z);
                    }
                  },
                  child: PageSlotView(
                    pictures: widget.pictures,
                    doc: widget.doc,
                    slot: i,
                    original: widget.original,
                    full: true,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pinch to zoom 1x to 5x for one page.
class _Zoomable extends StatefulWidget {
  const _Zoomable({
    super.key,
    required this.child,
    required this.onZoomChanged,
  });

  final Widget child;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_Zoomable> createState() => _ZoomableState();
}

class _ZoomableState extends State<_Zoomable> {
  final TransformationController _transform = TransformationController();

  @override
  void initState() {
    super.initState();
    _transform.addListener(_changed);
  }

  void _changed() =>
      widget.onZoomChanged(_transform.value.getMaxScaleOnAxis() > 1.02);

  @override
  void dispose() {
    _transform.removeListener(_changed);
    _transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return InteractiveViewer(
      transformationController: _transform,
      minScale: 1,
      maxScale: 5,
      child: SizedBox.expand(child: widget.child),
    );
  }
}

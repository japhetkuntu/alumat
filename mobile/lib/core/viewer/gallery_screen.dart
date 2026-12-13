import 'dart:async';

import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/viewer/viewer_bar.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

/// One picture in a gallery, with what its caption says.
class GalleryPhoto {
  const GalleryPhoto(this.url, {this.caption});

  final String url;
  final String? caption;
}

/// Fetches the next page of a long gallery and returns every photo so far, or null when it failed.
typedef GalleryLoadMore = Future<List<GalleryPhoto>?> Function();

/// Opens pictures full screen over the page, at [initialIndex].
///
/// Give [total] and [loadMore] when there are more photos than were loaded: the gallery asks for the next page as the
/// member nears the end, so a 300-photo album swipes straight through.
Future<void> openGallery(
  BuildContext context,
  List<GalleryPhoto> photos, {
  int initialIndex = 0,
  String? title,
  int? total,
  GalleryLoadMore? loadMore,
}) => Navigator.of(context, rootNavigator: true).push(
  PageRouteBuilder<void>(
    opaque: false,
    transitionDuration: const Duration(milliseconds: 200),
    reverseTransitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (_, _, _) => GalleryScreen(
      photos: photos,
      initialIndex: initialIndex,
      title: title,
      total: total,
      loadMore: loadMore,
    ),
    transitionsBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  ),
);

/// Pictures full screen, one at a time: swipe sideways for the next, pinch or double-tap to zoom, tap to show or hide
/// the bars, swipe down to close. A strip of thumbnails at the bottom jumps straight to any picture.
class GalleryScreen extends StatefulWidget {
  const GalleryScreen({
    required this.photos,
    this.initialIndex = 0,
    this.title,
    this.total,
    this.loadMore,
    this.source,
    super.key,
  });

  final List<GalleryPhoto> photos;
  final int initialIndex;
  final String? title;

  /// How many photos there are in all, when only some are loaded.
  final int? total;
  final GalleryLoadMore? loadMore;

  /// Where a single picture came from, shown under the title in place of a count.
  final Uri? source;

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  static const _thumbSize = 52.0;
  static const _thumbGap = 4.0;

  late List<GalleryPhoto> _photos = widget.photos;
  late int _index = widget.initialIndex.clamp(0, widget.photos.length - 1);
  late final PageController _pages = PageController(initialPage: _index);
  final _thumbs = ScrollController();
  bool _chrome = true;
  bool _zoomed = false;
  double _drag = 0;
  bool _loadingMore = false;
  bool _noMore = false;

  int get _count => widget.total ?? _photos.length;
  bool get _hasMore => widget.loadMore != null && !_noMore && _photos.length < _count;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _precacheAround(_index);
      _keepThumbInView(animate: false);
      unawaited(_maybeLoadMore());
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    _thumbs.dispose();
    super.dispose();
  }

  void _onPage(int i) {
    setState(() {
      _index = i;
      _zoomed = false;
    });
    _precacheAround(i);
    _keepThumbInView();
    unawaited(_maybeLoadMore());
  }

  /// Fetches the neighbours first, so the next swipe shows a picture instead of a spinner.
  void _precacheAround(int i) {
    for (final j in [i + 1, i - 1, i + 2]) {
      if (j >= 0 && j < _photos.length) {
        precacheImage(CachedNetworkImageProvider(_photos[j].url), context).ignore();
      }
    }
  }

  Future<void> _maybeLoadMore() async {
    if (!_hasMore || _loadingMore || _index < _photos.length - 4) return;
    setState(() => _loadingMore = true);
    final more = await widget.loadMore!();
    if (!mounted) return;
    setState(() {
      _loadingMore = false;
      if (more == null) return; // Failed: the next swipe tries again.
      if (more.length <= _photos.length) _noMore = true;
      _photos = more;
    });
  }

  void _keepThumbInView({bool animate = true}) {
    if (!_thumbs.hasClients) return;
    final width = _thumbs.position.viewportDimension;
    final target = (_index * (_thumbSize + _thumbGap) - (width - _thumbSize) / 2).clamp(
      0.0,
      _thumbs.position.maxScrollExtent,
    );
    if (animate) {
      _thumbs.animateTo(target, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    } else {
      _thumbs.jumpTo(target);
    }
  }

  void _jumpTo(int i) {
    if ((i - _index).abs() > 3) {
      _pages.jumpToPage(i);
    } else {
      _pages.animateToPage(i, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photos[_index];
    final many = _count > 1;
    final fade = (1 - (_drag.abs() / 400)).clamp(0.0, 1.0);
    final caption = photo.caption?.trim() ?? '';
    final title = widget.title ?? 'Photos';
    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: fade),
      extendBodyBehindAppBar: true,
      appBar: _chrome && _drag == 0
          ? ViewerBar(
              title: title,
              uri: Uri.parse(photo.url),
              subtitle: many ? '${_index + 1} of $_count' : (widget.source == null ? '' : null),
              dark: true,
            )
          : null,
      body: GestureDetector(
        onVerticalDragUpdate: _zoomed ? null : (d) => setState(() => _drag += d.delta.dy),
        onVerticalDragEnd: _zoomed
            ? null
            : (d) {
                if (_drag.abs() > 120 || d.velocity.pixelsPerSecond.dy.abs() > 900) {
                  Navigator.of(context).maybePop();
                } else {
                  setState(() => _drag = 0);
                }
              },
        child: Stack(
          children: [
            Transform.translate(
              offset: Offset(0, _drag),
              child: PageView.builder(
                controller: _pages,
                physics: _zoomed ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
                itemCount: _photos.length,
                onPageChanged: _onPage,
                itemBuilder: (_, i) => Semantics(
                  image: true,
                  label: [
                    if (many) 'Photo ${i + 1} of $_count',
                    if ((_photos[i].caption ?? '').trim().isNotEmpty) _photos[i].caption!.trim(),
                  ].join('. '),
                  child: _ZoomablePhoto(
                    key: ValueKey(_photos[i].url + i.toString()),
                    url: _photos[i].url,
                    onTap: () => setState(() => _chrome = !_chrome),
                    onZoomChanged: (z) {
                      if (i == _index && z != _zoomed) setState(() => _zoomed = z);
                    },
                  ),
                ),
              ),
            ),
            if (_chrome && _drag == 0 && (caption.isNotEmpty || many))
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.6),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.only(top: Gap.md, bottom: Gap.sm),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (caption.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.md),
                              child: Text(
                                caption,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: Colors.white),
                              ),
                            ),
                          if (many) _thumbStrip(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _thumbStrip() => SizedBox(
    height: _thumbSize,
    child: ListView.separated(
      controller: _thumbs,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: Gap.page),
      itemCount: _photos.length + (_hasMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(width: _thumbGap),
      itemBuilder: (_, i) {
        if (i == _photos.length) {
          return const SizedBox.square(
            dimension: _thumbSize,
            child: Center(
              child: SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator.adaptive(
                  strokeWidth: 2,
                  backgroundColor: Colors.white24,
                ),
              ),
            ),
          );
        }
        final current = i == _index;
        return Semantics(
          button: true,
          selected: current,
          label: 'Show photo ${i + 1}',
          child: GestureDetector(
            onTap: () => _jumpTo(i),
            child: Container(
              width: _thumbSize,
              height: _thumbSize,
              foregroundDecoration: BoxDecoration(
                border: Border.all(color: current ? Colors.white : Colors.transparent, width: 2),
              ),
              child: Opacity(
                opacity: current ? 1 : 0.55,
                child: CachedNetworkImage(
                  imageUrl: _photos[i].url,
                  fit: BoxFit.cover,
                  memCacheWidth: 160,
                  placeholder: (_, _) => const ColoredBox(color: Colors.white10),
                  errorWidget: (_, _, _) => const ColoredBox(color: Colors.white10),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// One picture that zooms on its own: pinch, or double-tap where you want to look closer.
class _ZoomablePhoto extends StatefulWidget {
  const _ZoomablePhoto({
    required this.url,
    required this.onTap,
    required this.onZoomChanged,
    super.key,
  });

  final String url;
  final VoidCallback onTap;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<_ZoomablePhoto> with SingleTickerProviderStateMixin {
  final _zoom = TransformationController();
  late final AnimationController _zoomAnimation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  Animation<Matrix4>? _zoomTween;
  TapDownDetails? _doubleTapAt;
  bool _zoomedIn = false;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    _zoomAnimation.addListener(() {
      if (_zoomTween != null) _zoom.value = _zoomTween!.value;
    });
    _zoom.addListener(() {
      final zoomed = _zoom.value.getMaxScaleOnAxis() > 1.01;
      if (zoomed != _zoomedIn) {
        setState(() => _zoomedIn = zoomed);
        widget.onZoomChanged(zoomed);
      }
    });
  }

  @override
  void dispose() {
    _zoomAnimation.dispose();
    _zoom.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    final at = _doubleTapAt?.localPosition ?? Offset.zero;
    final end = _zoomedIn
        ? Matrix4.identity()
        : (Matrix4.identity()
            ..translateByDouble(-at.dx * 1.5, -at.dy * 1.5, 0, 1)
            ..scaleByDouble(2.5, 2.5, 1, 1));
    _zoomTween = Matrix4Tween(
      begin: _zoom.value,
      end: end,
    ).animate(CurvedAnimation(parent: _zoomAnimation, curve: Curves.easeOut));
    _zoomAnimation.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: widget.onTap,
    onDoubleTapDown: (d) => _doubleTapAt = d,
    onDoubleTap: _toggleZoom,
    child: InteractiveViewer(
      transformationController: _zoom,
      maxScale: 5,
      // Unzoomed, a one-finger drag belongs to the gallery: sideways for the next photo, down to close.
      panEnabled: _zoomedIn,
      child: SizedBox.expand(
        child: CachedNetworkImage(
          key: ValueKey(_attempt),
          imageUrl: widget.url,
          fit: BoxFit.contain,
          placeholder: (_, _) => const Center(
            child: CircularProgressIndicator.adaptive(backgroundColor: Colors.white24),
          ),
          errorWidget: (_, _, _) => ViewerProblem(
            dark: true,
            title: "This picture didn't load",
            message: 'Check your connection and try again.',
            onRetry: () => setState(() => _attempt++),
          ),
        ),
      ),
    ),
  );
}

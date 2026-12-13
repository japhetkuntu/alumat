import 'dart:async';

import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/viewer/gallery_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

/// The pictures of a post or event, laid out by how many there are, each opening the gallery at that picture.
///
/// One fills the width. Two sit side by side. Three put one large beside two small. Four or more show four, and the
/// last says how many more there are.
class PhotoGrid extends StatelessWidget {
  const PhotoGrid({
    required this.urls,
    this.title,
    this.gallery,
    this.galleryOffset = 0,
    super.key,
  });

  final List<String> urls;

  /// What the gallery's bar says.
  final String? title;

  /// Every picture the gallery should swipe through, when that is more than [urls] (a cover shown above, say).
  /// [galleryOffset] is where [urls] start in it.
  final List<String>? gallery;
  final int galleryOffset;

  static const _gap = 3.0;

  void _open(BuildContext context, int i) {
    final all = gallery ?? urls;
    unawaited(
      openGallery(
        context,
        [for (final u in all) GalleryPhoto(u)],
        initialIndex: (gallery == null ? 0 : galleryOffset) + i,
        title: title,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) return const SizedBox.shrink();
    final n = urls.length;
    Widget tile(int i, {int more = 0}) => _Tile(
      url: urls[i],
      label: 'Photo ${i + 1} of $n',
      more: more,
      onTap: () => _open(context, i),
    );

    if (n == 1) return AspectRatio(aspectRatio: 16 / 9, child: tile(0));
    if (n == 2) {
      return AspectRatio(
        aspectRatio: 2,
        child: Row(
          children: [
            Expanded(child: tile(0)),
            const SizedBox(width: _gap),
            Expanded(child: tile(1)),
          ],
        ),
      );
    }
    if (n == 3) {
      return AspectRatio(
        aspectRatio: 3 / 2,
        child: Row(
          children: [
            Expanded(flex: 2, child: tile(0)),
            const SizedBox(width: _gap),
            Expanded(
              child: Column(
                children: [
                  Expanded(child: tile(1)),
                  const SizedBox(height: _gap),
                  Expanded(child: tile(2)),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(child: tile(0)),
                const SizedBox(width: _gap),
                Expanded(child: tile(1)),
              ],
            ),
          ),
          const SizedBox(height: _gap),
          Expanded(
            child: Row(
              children: [
                Expanded(child: tile(2)),
                const SizedBox(width: _gap),
                Expanded(child: tile(3, more: n - 4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.url, required this.label, required this.onTap, this.more = 0});

  final String url;
  final String label;
  final VoidCallback onTap;
  final int more;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: more > 0 ? '$label, and $more more' : label,
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            memCacheWidth: 800,
            placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
            errorWidget: (_, _, _) => const ColoredBox(
              color: AppColors.muted,
              child: Icon(Icons.image_not_supported_outlined, color: AppColors.mutedForeground),
            ),
          ),
          if (more > 0)
            ColoredBox(
              color: Colors.black.withValues(alpha: 0.55),
              child: Center(
                child: Text(
                  '+$more',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

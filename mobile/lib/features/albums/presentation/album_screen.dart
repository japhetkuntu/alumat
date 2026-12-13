import 'dart:async';

import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/viewer/gallery_screen.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/albums/domain/album_models.dart';
import 'package:alumunion_app/features/albums/presentation/albums_providers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// One album: what it is, then its photos in a grid that loads more as you scroll. A photo opens the gallery there,
/// and the gallery keeps loading the rest of the album as you swipe.
class AlbumScreen extends ConsumerWidget {
  const AlbumScreen({required this.albumId, super.key});

  final String albumId;

  Future<void> _refresh(WidgetRef ref) async {
    ref
      ..invalidate(albumProvider(albumId))
      ..invalidate(albumPhotosProvider(albumId));
    await Future.wait([
      ref.read(albumProvider(albumId).future),
      ref.read(albumPhotosProvider(albumId).future),
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final album = ref.watch(albumProvider(albumId));
    return Scaffold(
      appBar: AppBar(),
      body: switch (album) {
        AsyncValue(:final value?) => RefreshIndicator.adaptive(
          onRefresh: () => _refresh(ref),
          child: _AlbumView(album: value),
        ),
        AsyncValue(:final error?) => ErrorState(
          error: error,
          title: error is ApiException && error.statusCode == 404
              ? 'This album is no longer here'
              : "This album couldn't load",
          onRetry: () => ref.invalidate(albumProvider(albumId)),
        ),
        _ => const _AlbumSkeleton(),
      },
    );
  }
}

class _AlbumView extends ConsumerWidget {
  const _AlbumView({required this.album});

  final PhotoAlbum album;

  static const _gap = 2.0;

  /// Opens the gallery at [index], wired to load the rest of the album as the member swipes.
  void _openAt(BuildContext context, WidgetRef ref, int index) {
    final provider = albumPhotosProvider(album.id);
    final list = ref.read(provider).value;
    if (list == null) return;
    List<GalleryPhoto> asGallery(List<AlbumPhoto> photos) => [
      for (final p in photos) GalleryPhoto(p.url, caption: p.caption),
    ];
    unawaited(
      openGallery(
        context,
        asGallery(list.items),
        initialIndex: index,
        title: album.title,
        total: list.totalCount > list.items.length ? list.totalCount : null,
        loadMore: () async {
          await ref.read(provider.notifier).loadMore();
          final next = ref.read(provider).value;
          if (next == null || next.loadMoreError != null) return null;
          return asGallery(next.items);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final photos = ref.watch(albumPhotosProvider(album.id));
    final settings = ref.watch(communitySettingsProvider).orDefault;
    final who = album.isForGroup
        ? 'Group members only'
        : album.isForYears
        ? album.yearGroups!.map(settings.yearLabel).join(', ')
        : null;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.lg),
          sliver: SliverList.list(
            children: [
              if (who != null) ...[
                Align(alignment: Alignment.centerLeft, child: Tag(who)),
                const SizedBox(height: Gap.sm),
              ],
              Text(album.title, style: theme.textTheme.headlineSmall),
              const SizedBox(height: Gap.xs),
              Text(
                '${album.countLabel} · Added ${Format.date(album.createdAt)}',
                style: theme.textTheme.bodySmall,
              ),
              if ((album.description ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: Gap.md),
                Text(album.description!.trim(), style: theme.textTheme.bodyMedium),
              ],
            ],
          ),
        ),
        ...switch (photos) {
          AsyncValue(:final value?) when value.items.isEmpty => [
            const SliverToBoxAdapter(
              child: EmptyState(
                icon: Icons.photo_outlined,
                title: 'No photos in this album yet',
                message: 'Photos appear here as soon as they are added.',
              ),
            ),
          ],
          AsyncValue(:final value?) => [
            SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: _gap,
                mainAxisSpacing: _gap,
              ),
              itemCount: value.items.length,
              itemBuilder: (_, i) {
                final photo = value.items[i];
                final caption = photo.caption?.trim() ?? '';
                return Semantics(
                  button: true,
                  label:
                      'Photo ${i + 1} of ${value.totalCount}${caption.isEmpty ? '' : '. $caption'}',
                  excludeSemantics: true,
                  child: GestureDetector(
                    onTap: () => _openAt(context, ref, i),
                    child: CachedNetworkImage(
                      imageUrl: photo.url,
                      fit: BoxFit.cover,
                      memCacheWidth: 400,
                      placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
                      errorWidget: (_, _, _) => const ColoredBox(
                        color: AppColors.muted,
                        child: Icon(
                          Icons.image_not_supported_outlined,
                          color: AppColors.mutedForeground,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            SliverToBoxAdapter(
              child: LoadMoreFooter(
                list: value,
                onLoadMore: () => ref.read(albumPhotosProvider(album.id).notifier).loadMore(),
              ),
            ),
          ],
          AsyncValue(:final error?) => [
            SliverToBoxAdapter(
              child: ErrorState(
                error: error,
                title: "The photos couldn't load",
                onRetry: () => ref.invalidate(albumPhotosProvider(album.id)),
              ),
            ),
          ],
          _ => [
            SliverToBoxAdapter(
              child: SkeletonScope(
                label: 'Loading photos',
                child: GridView.count(
                  crossAxisCount: 3,
                  crossAxisSpacing: _gap,
                  mainAxisSpacing: _gap,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [for (var i = 0; i < 9; i++) const Skeleton(height: double.infinity)],
                ),
              ),
            ),
          ],
        },
        const SliverToBoxAdapter(child: SizedBox(height: Gap.xxl)),
      ],
    );
  }
}

class _AlbumSkeleton extends StatelessWidget {
  const _AlbumSkeleton();

  @override
  Widget build(BuildContext context) => SkeletonScope(
    label: 'Loading album',
    child: ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.lg),
      children: [
        const Skeleton(width: 260, height: 26),
        const SizedBox(height: Gap.sm),
        const Skeleton(width: 140, height: 12),
        const SizedBox(height: Gap.lg),
        GridView.count(
          crossAxisCount: 3,
          crossAxisSpacing: 2,
          mainAxisSpacing: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [for (var i = 0; i < 9; i++) const Skeleton(height: double.infinity)],
        ),
      ],
    ),
  );
}

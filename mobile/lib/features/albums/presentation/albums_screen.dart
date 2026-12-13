import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/albums/domain/album_models.dart';
import 'package:alumunion_app/features/albums/presentation/albums_providers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class AlbumsScreen extends ConsumerStatefulWidget {
  const AlbumsScreen({super.key});

  @override
  ConsumerState<AlbumsScreen> createState() => _AlbumsScreenState();
}

class _AlbumsScreenState extends ConsumerState<AlbumsScreen> {
  final _search = TextEditingController();
  String _query = '';
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _query = text.trim());
    });
  }

  void _clear() {
    _debounce?.cancel();
    _search.clear();
    setState(() => _query = '');
  }

  Future<void> _refresh() async {
    ref.invalidate(albumListProvider(_query));
    await ref.read(albumListProvider(_query).future);
  }

  @override
  Widget build(BuildContext context) {
    final albums = ref.watch(albumListProvider(_query));
    const padding = EdgeInsets.symmetric(horizontal: Gap.page);
    return Scaffold(
      appBar: AppBar(title: const Text('Photo albums')),
      body: RefreshIndicator.adaptive(
        onRefresh: _refresh,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.lg),
              sliver: SliverToBoxAdapter(
                child: TextField(
                  controller: _search,
                  onChanged: _onSearch,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search albums',
                    prefixIcon: const Icon(Icons.search, color: AppColors.mutedForeground),
                    suffixIcon: ListenableBuilder(
                      listenable: _search,
                      builder: (_, _) => _search.text.isEmpty
                          ? const SizedBox.shrink()
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close),
                              onPressed: _clear,
                            ),
                    ),
                  ),
                ),
              ),
            ),
            ...switch (albums) {
              AsyncValue(:final value?) when value.items.isEmpty => [
                SliverToBoxAdapter(
                  child: _query.isNotEmpty
                      ? EmptyState(
                          icon: Icons.search,
                          title: 'No album matches "$_query"',
                          message: 'Try a shorter word, or the name of the event.',
                          action: 'Clear search',
                          onAction: _clear,
                        )
                      : const EmptyState(
                          icon: Icons.photo_library_outlined,
                          title: 'Photos from events and reunions',
                          message:
                              'When your institution shares photos from homecoming, dinners and visits, '
                              'they will be here.',
                        ),
                ),
              ],
              AsyncValue(:final value?) => [
                SliverPadding(
                  padding: padding,
                  sliver: SliverGrid.builder(
                    gridDelegate: AlbumCard.gridFor(context),
                    itemCount: value.items.length,
                    itemBuilder: (_, i) => AlbumCard(
                      album: value.items[i],
                      onTap: () => context.push(Routes.album(value.items[i].id)),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: LoadMoreFooter(
                    list: value,
                    onLoadMore: () => ref.read(albumListProvider(_query).notifier).loadMore(),
                  ),
                ),
              ],
              AsyncValue(:final error?) => [
                SliverToBoxAdapter(
                  child: ErrorState(error: error, onRetry: _refresh, title: "Albums couldn't load"),
                ),
              ],
              _ => [
                SliverPadding(
                  padding: padding,
                  sliver: SliverToBoxAdapter(
                    child: SkeletonScope(
                      label: 'Loading albums',
                      child: GridView(
                        gridDelegate: AlbumCard.gridFor(context),
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        children: const [
                          _CardSkeleton(),
                          _CardSkeleton(),
                          _CardSkeleton(),
                          _CardSkeleton(),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            },
            const SliverToBoxAdapter(child: SizedBox(height: Gap.xxl)),
          ],
        ),
      ),
    );
  }
}

/// An album as a square cover with its name and how many photos it holds.
class AlbumCard extends StatelessWidget {
  const AlbumCard({required this.album, required this.onTap, super.key});

  final PhotoAlbum album;
  final VoidCallback onTap;

  /// Two to a row, each a square cover above room for two lines of title and the count, so every cover lines up
  /// whatever the titles' length and the member's text size.
  static SliverGridDelegate gridFor(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width - Gap.page * 2;
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 2,
      crossAxisSpacing: Gap.md,
      mainAxisSpacing: Gap.lg,
      mainAxisExtent: (width - Gap.md) / 2 + _wordsHeight(context),
    );
  }

  static double _wordsHeight(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle? s) => scaler.scale(s?.fontSize ?? 14) * (s?.height ?? 1.3);
    return Gap.sm + line(theme.titleSmall) * 2 + 2 + line(theme.bodySmall) + 2;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cover = album.coverImageUrl;
    return Semantics(
      button: true,
      label: '${album.title}, ${album.countLabel}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The cover takes what the words leave: square, as the grid sizes each cell for that.
            Expanded(
              child: SizedBox(
                width: double.infinity,
                child: cover == null || cover.isEmpty
                    ? const ColoredBox(
                        color: AppColors.muted,
                        child: Icon(
                          Icons.photo_library_outlined,
                          size: 36,
                          color: AppColors.mutedForeground,
                        ),
                      )
                    : CachedNetworkImage(
                        imageUrl: cover,
                        fit: BoxFit.cover,
                        memCacheWidth: 600,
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
            ),
            SizedBox(
              height: _wordsHeight(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: Gap.sm),
                  Text(
                    album.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(album.countLabel, maxLines: 1, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardSkeleton extends StatelessWidget {
  const _CardSkeleton();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: Skeleton(height: double.infinity)),
      SizedBox(height: Gap.sm),
      Skeleton(width: 120, height: 14),
      SizedBox(height: Gap.xs),
      Skeleton(width: 60, height: 12),
    ],
  );
}

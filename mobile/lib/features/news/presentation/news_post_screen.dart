import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/html_body.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/news/domain/news_models.dart';
import 'package:alumunion_app/features/news/presentation/news_providers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class NewsPostScreen extends ConsumerWidget {
  const NewsPostScreen({required this.postId, super.key});

  final String postId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final post = ref.watch(newsPostProvider(postId));
    return Scaffold(
      appBar: AppBar(),
      body: switch (post) {
        AsyncValue(:final value?) => _Article(post: value),
        AsyncValue(:final error?) => ErrorState(
          error: error,
          title: "This article couldn't load",
          onRetry: () => ref.invalidate(newsPostProvider(postId)),
        ),
        _ => const Padding(
          padding: EdgeInsets.all(Gap.page),
          child: SkeletonScope(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Skeleton(width: 120, height: 12),
                SizedBox(height: Gap.md),
                Skeleton(width: 300, height: 26),
                SizedBox(height: Gap.sm),
                Skeleton(width: 220, height: 26),
                SizedBox(height: Gap.xl),
                Skeleton(),
                SizedBox(height: Gap.sm),
                Skeleton(),
                SizedBox(height: Gap.sm),
                Skeleton(width: 240),
              ],
            ),
          ),
        ),
      },
    );
  }
}

class _Article extends StatelessWidget {
  const _Article({required this.post});

  final NewsPost post;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = [if (post.category.isNotEmpty) post.category, Format.date(post.date)].join(' · ');
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
      children: [
        Text(meta, style: theme.textTheme.labelSmall),
        const SizedBox(height: Gap.sm),
        Text(post.title, style: theme.textTheme.headlineSmall),
        if (post.authorName != null) ...[
          const SizedBox(height: Gap.sm),
          Text('By ${post.authorName}', style: theme.textTheme.bodySmall),
        ],
        if (post.coverImage != null) ...[
          const SizedBox(height: Gap.lg),
          AspectRatio(
            aspectRatio: 16 / 9,
            child: CachedNetworkImage(
              imageUrl: post.coverImage!,
              fit: BoxFit.cover,
              placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
              errorWidget: (_, _, _) => const ColoredBox(color: AppColors.muted),
            ),
          ),
        ],
        const SizedBox(height: Gap.lg),
        HtmlBody(post.content),
      ],
    );
  }
}

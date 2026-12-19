import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/news/domain/news_models.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

/// A story as a photo card, for the row of latest news on Home.
class NewsCard extends StatelessWidget {
  const NewsCard({required this.post, required this.onTap, super.key});

  final NewsPost post;
  final VoidCallback onTap;

  static const photoHeight = 140.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final image = post.coverImage;
    final title = theme.textTheme.titleSmall?.copyWith(fontSize: 16);
    final empty = ColoredBox(
      color: Color.alphaBlend(primary.withValues(alpha: 0.10), AppColors.surface),
      child: Center(child: Icon(Icons.campaign_rounded, size: 44, color: primary)),
    );
    return Panel(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: photoHeight,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (image == null || image.isEmpty)
                  empty
                else
                  CachedNetworkImage(
                    imageUrl: image,
                    fit: BoxFit.cover,
                    placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
                    errorWidget: (_, _, _) => empty,
                  ),
                if (post.isPinned)
                  const Positioned(
                    left: Gap.md,
                    top: Gap.md,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: AppColors.surface),
                      child: Tag('Pinned'),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, Gap.md, 14, Gap.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Two lines even for a short title, so the cards in the row end level.
                Stack(
                  children: [
                    // Holds two lines open for a short title, so the cards in the row end level.
                    ExcludeSemantics(child: Text('\n', maxLines: 2, style: title)),
                    Text(post.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: title),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  [if (post.category.isNotEmpty) post.category, Format.ago(post.date)].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

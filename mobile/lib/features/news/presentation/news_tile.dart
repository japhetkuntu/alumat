import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/features/news/domain/news_models.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

class NewsTile extends StatelessWidget {
  const NewsTile({required this.post, required this.onTap, super.key});

  final NewsPost post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = [
      if (post.isPinned) 'Pinned',
      if (post.category.isNotEmpty) post.category,
      Format.ago(post.date),
    ].join(' · ');
    final cover = post.coverImage;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(meta, style: theme.textTheme.labelSmall),
                  const SizedBox(height: Gap.xs),
                  Text(
                    post.title,
                    style: theme.textTheme.titleSmall?.copyWith(fontSize: 15),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (post.excerpt.isNotEmpty) ...[
                    const SizedBox(height: Gap.xs),
                    Text(
                      post.excerpt,
                      style: theme.textTheme.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            if (cover != null) ...[
              const SizedBox(width: Gap.md),
              SizedBox.square(
                dimension: 72,
                child: CachedNetworkImage(
                  imageUrl: cover,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
                  errorWidget: (_, _, _) => const ColoredBox(color: AppColors.muted),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

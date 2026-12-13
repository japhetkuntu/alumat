import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/resources/domain/resource_models.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

/// How often a resource has been used, in the right word for what it is.
String? usageOf(Resource r) {
  final n = r.downloadCount;
  if (n <= 0) return null;
  final word = switch (r.kind) {
    ResourceKind.pdf ||
    ResourceKind.document ||
    ResourceKind.file => n == 1 ? 'download' : 'downloads',
    _ => n == 1 ? 'view' : 'views',
  };
  return '$n $word';
}

/// A picture for the resource: its banner, or a square with the icon for its kind.
class ResourceThumb extends StatelessWidget {
  const ResourceThumb({required this.resource, this.size = 72, super.key});

  final Resource resource;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: AppColors.muted,
      child: Center(
        child: Icon(resource.kind.icon, size: size * 0.4, color: AppColors.mutedForeground),
      ),
    );
    final url = resource.bannerImageUrl ?? '';
    return SizedBox.square(
      dimension: size,
      child: url.isEmpty
          ? fallback
          : CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
              errorWidget: (_, _, _) => fallback,
            ),
    );
  }
}

/// One item in the library: picture, category, title, a line about it, and what kind it is.
class ResourceTile extends StatelessWidget {
  const ResourceTile({required this.resource, required this.onTap, super.key});

  final Resource resource;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = resource;
    final tags = [
      if (r.category.isNotEmpty) Tag(r.category),
      if ((r.communityName ?? '').isNotEmpty) Tag(r.communityName!, tone: TagTone.brand),
    ];
    final usage = usageOf(r);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ResourceThumb(resource: r),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (tags.isNotEmpty) ...[
                    Wrap(spacing: Gap.xs, runSpacing: Gap.xs, children: tags),
                    const SizedBox(height: Gap.xs),
                  ],
                  Text(r.title, style: theme.textTheme.titleSmall),
                  if (r.excerpt.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      r.excerpt,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: Gap.xs),
                  Row(
                    children: [
                      Icon(r.kind.icon, size: 16, color: AppColors.mutedForeground),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          [r.kind.label, 'Added ${Format.ago(r.createdAt)}', ?usage].join(' · '),
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

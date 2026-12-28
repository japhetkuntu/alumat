import 'dart:ui';

import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/lines_text.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/spotlights/domain/spotlight_models.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// "Dec 2026", the month a story was featured.
String featuredMonthLabel(DateTime month) => DateFormat('MMM y').format(month.toLocal());

/// A story's photo, whole: most are portraits, so a blurred copy fills the frame behind the photo instead of
/// cropping into someone's face.
class SpotlightPhoto extends StatelessWidget {
  const SpotlightPhoto({required this.url, this.onTap, super.key});

  final String url;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 16 / 9,
    child: GestureDetector(
      onTap: onTap,
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: AppColors.muted),
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Opacity(
                opacity: 0.5,
                child: CachedNetworkImage(imageUrl: url, fit: BoxFit.cover, memCacheWidth: 200),
              ),
            ),
            CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.contain,
              memCacheWidth: 1000,
              placeholder: (_, _) => const SizedBox.shrink(),
              errorWidget: (_, _, _) =>
                  const Icon(Icons.image_not_supported_outlined, color: AppColors.mutedForeground),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Who a story is about: one photo, or up to three overlapping for a shared birthday.
class SpotlightPeople extends ConsumerWidget {
  const SpotlightPeople({required this.spotlight, this.size = 40, super.key});

  final Spotlight spotlight;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(communitySettingsProvider).orDefault;
    final people = spotlight.people.take(3).toList();
    final year = spotlight.memberGraduationYear ?? 0;
    final overlap = size * 0.3;
    return Row(
      children: [
        SizedBox(
          width: size + (people.length - 1) * (size - overlap),
          height: size,
          child: Stack(
            children: [
              for (final (i, p) in people.indexed.toList().reversed)
                Positioned(
                  left: i * (size - overlap),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: people.length > 1
                          ? Border.all(color: AppColors.surface, width: 2)
                          : null,
                    ),
                    child: PersonAvatar(name: p.name, photoUrl: p.profilePictureUrl, size: size),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: Gap.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                spotlight.peopleLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall,
              ),
              // The line is held open without a year, so story cards stay one height.
              LinesText(
                year > 0 && spotlight.coCelebrants.isEmpty ? settings.yearLabel(year) : '',
                lines: 1,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A story in the list: its photo, who it is about, its title and the start of the story.
class SpotlightCard extends StatelessWidget {
  const SpotlightCard({required this.spotlight, required this.onTap, super.key});

  final Spotlight spotlight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final image = spotlight.imageUrl;
    final month = spotlight.featuredMonth;
    return Material(
      color: AppColors.surface,
      shape: const RoundedRectangleBorder(side: BorderSide(color: AppColors.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Every story has the picture area and the same number of lines, so the cards are all one height.
            if (image != null && image.isNotEmpty)
              SpotlightPhoto(url: image)
            else
              AspectRatio(
                aspectRatio: 16 / 9,
                child: ColoredBox(
                  color: Color.alphaBlend(
                    theme.colorScheme.primary.withValues(alpha: 0.10),
                    AppColors.surface,
                  ),
                  child: Icon(Icons.star_rounded, size: 40, color: theme.colorScheme.primary),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(Gap.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SpotlightPeople(spotlight: spotlight),
                  const SizedBox(height: Gap.md),
                  Wrap(
                    spacing: Gap.sm,
                    runSpacing: Gap.xs,
                    children: [
                      if (spotlight.isBirthday) const Tag('Birthday', tone: TagTone.brand),
                      if (spotlight.isFeatured) const Tag('Featured', tone: TagTone.brand),
                      if (month != null) Tag(featuredMonthLabel(month)),
                      if (!spotlight.isBirthday && !spotlight.isFeatured && month == null)
                        const Tag('Story'),
                    ],
                  ),
                  const SizedBox(height: Gap.sm),
                  LinesText(spotlight.title, lines: 2, style: theme.textTheme.titleMedium),
                  const SizedBox(height: Gap.xs),
                  LinesText(
                    spotlight.paragraphs.join(' '),
                    lines: 3,
                    style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
                  ),
                  const SizedBox(height: Gap.sm),
                  Text(Format.date(spotlight.createdAt), style: theme.textTheme.labelSmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

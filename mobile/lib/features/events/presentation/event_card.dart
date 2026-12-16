import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/date_block.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/events/domain/event_models.dart';
import 'package:alumunion_app/features/events/presentation/event_going.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

/// An event as a photo card, for the row of upcoming events on Home.
class EventCard extends StatelessWidget {
  const EventCard({required this.event, required this.going, required this.onTap, super.key});

  final AlumniEvent event;
  final bool going;
  final VoidCallback onTap;

  static const photoHeight = 140.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final place = event.venue.trim();
    final image = event.coverImage;
    final empty = ColoredBox(
      color: Color.alphaBlend(primary.withValues(alpha: 0.10), AppColors.surface),
      child: Center(child: Icon(Icons.event_rounded, size: 44, color: primary)),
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
                Positioned(
                  left: Gap.md,
                  top: Gap.md,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: DateBlock(event.startDate),
                  ),
                ),
                Positioned(
                  right: Gap.md,
                  bottom: Gap.md,
                  child: EventCardFaces(event: event),
                ),
                if (going)
                  const Positioned(
                    right: Gap.md,
                    top: Gap.md,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: AppColors.surface),
                      child: Tag("You're going", tone: TagTone.success),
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
                Text(
                  event.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(fontSize: 16),
                ),
                const SizedBox(height: 3),
                Text(
                  [Format.time(event.startDate), if (place.isNotEmpty) place].join(' · '),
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

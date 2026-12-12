import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/date_block.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/events/domain/event_models.dart';
import 'package:material_ui/material_ui.dart';

/// An event in a list: its day, what and where, and where the member stands with it.
class EventTile extends StatelessWidget {
  const EventTile({required this.event, required this.going, required this.onTap, super.key});

  final AlumniEvent event;
  final bool going;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final place = event.venue.trim();
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DateBlock(event.startDate),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.title,
                    style: theme.textTheme.titleSmall?.copyWith(fontSize: 15),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [Format.time(event.startDate), if (place.isNotEmpty) place].join(' · '),
                    style: theme.textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: Gap.sm),
                  Wrap(spacing: 6, runSpacing: 6, children: _tags()),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _tags() => [
    if (event.isCancelled)
      const Tag('Cancelled', tone: TagTone.danger)
    else if (going)
      const Tag("You're going", tone: TagTone.success)
    else if (event.isHappeningNow)
      const Tag('Happening now', tone: TagTone.brand)
    else if (!event.isPast && event.isFull)
      const Tag('Full')
    else if (!event.isPast && event.registrationClosed)
      const Tag('Registration closed'),
    if (!event.isPast && !going && !event.isCancelled)
      Tag(event.isTicketed && (event.ticketPrice ?? 0) > 0 ? _price(event) : 'Free'),
  ];

  static String _price(AlumniEvent e) =>
      e.onSale.length > 1 ? 'From ${Format.money(e.ticketPrice!)}' : Format.money(e.ticketPrice!);
}

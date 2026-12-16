import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/features/events/data/events_repository.dart';
import 'package:alumunion_app/features/events/domain/event_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Who is going to [event], or null while that is unknown, can't be told, or isn't shown here.
EventAttendees? _attendeesOf(WidgetRef ref, AlumniEvent event) {
  if (event.rsvpCount == 0 || event.isCancelled) return null;
  if (!ref.watch(communitySettingsProvider).orDefault.has(Feature.directory)) return null;
  return ref.watch(eventAttendeesProvider(event.id)).value;
}

/// Overlapping faces, first in front.
class FaceStack extends StatelessWidget {
  const FaceStack({required this.people, this.size = 32, this.max = 4, super.key});

  final List<EventAttendee> people;
  final double size;
  final int max;

  @override
  Widget build(BuildContext context) {
    // Photos first: a face says more than initials.
    final faces = [
      ...people.where((p) => (p.photoUrl ?? '').isNotEmpty),
      ...people.where((p) => (p.photoUrl ?? '').isEmpty),
    ].take(max).toList();
    final step = size * 0.84;
    return SizedBox(
      width: size + 4 + step * (faces.length - 1),
      height: size + 4,
      child: Stack(
        children: [
          for (final (i, p) in faces.indexed.toList().reversed)
            Positioned(
              left: i * step,
              child: DecoratedBox(
                decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: PersonAvatar(name: p.name, photoUrl: p.photoUrl, size: size),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Kwesi, Esther and 23 others are going", from the people who can be named and the seats taken.
String goingSentence(EventAttendees a, {required bool me, required bool past}) {
  final names = [if (me) 'You', for (final p in a.people.take(2)) p.name.split(' ').first];
  final others = a.total - names.length;
  final verb = past
      ? (names.length == 1 && others == 0 && !me ? 'was there' : 'were there')
      : (names.length == 1 && others == 0 && !me ? 'is going' : 'are going');
  if (names.isEmpty) {
    return a.total == 1
        ? '1 person ${past ? 'was there' : 'is going'}'
        : '${a.total} people ${past ? 'were there' : 'are going'}';
  }
  if (others > 0) {
    return '${names.join(', ')} and $others ${others == 1 ? 'other' : 'others'} $verb';
  }
  if (names.length == 1) return '${names.single} $verb';
  return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last} $verb';
}

/// The attendance line on an event's page: faces and names where they can be shown, otherwise
/// [fallback]. Tapping it lists everyone.
class EventGoing extends ConsumerWidget {
  const EventGoing({required this.event, required this.going, required this.fallback, super.key});

  final AlumniEvent event;
  final bool going;
  final Widget fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = _attendeesOf(ref, event);
    if (a == null || a.people.isEmpty) return fallback;
    final theme = Theme.of(context);
    final left = event.spacesLeft;
    return Padding(
      padding: const EdgeInsets.only(top: Gap.sm),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(Corner.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showModalBottomSheet<void>(
            context: context,
            useRootNavigator: true,
            showDragHandle: true,
            isScrollControlled: true,
            builder: (_) => _GoingSheet(attendees: a, past: event.isPast),
          ),
          child: Padding(
            padding: const EdgeInsets.all(Gap.md),
            child: Row(
              children: [
                FaceStack(people: a.people, size: 36),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        goingSentence(a, me: going, past: event.isPast),
                        style: theme.textTheme.titleSmall,
                      ),
                      if (left != null && !event.isPast)
                        Text(
                          left == 0
                              ? 'No spaces left'
                              : '$left ${left == 1 ? 'space' : 'spaces'} left',
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A few faces for the corner of an event's card. Nothing when nobody can be shown.
class EventCardFaces extends ConsumerWidget {
  const EventCardFaces({required this.event, super.key});

  final AlumniEvent event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = _attendeesOf(ref, event);
    if (a == null || a.people.isEmpty) return const SizedBox.shrink();
    final shown = a.people.length.clamp(0, 3);
    return Semantics(
      label: '${a.total} going',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FaceStack(people: a.people, size: 28, max: 3),
              if (a.total > shown)
                Padding(
                  padding: const EdgeInsets.only(left: 6, right: 8),
                  child: Text(
                    '+${a.total - shown}',
                    style: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(fontWeight: FontWeight.w600, fontFeatures: tabularFigures),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoingSheet extends ConsumerWidget {
  const _GoingSheet({required this.attendees, required this.past});

  final EventAttendees attendees;
  final bool past;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(communitySettingsProvider).orDefault;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.only(bottom: Gap.lg + MediaQuery.paddingOf(context).bottom),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.sm),
            child: Text(past ? 'Who was there' : "Who's going", style: theme.textTheme.titleMedium),
          ),
          for (final p in attendees.people)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: 2),
              leading: PersonAvatar(name: p.name, photoUrl: p.photoUrl, size: 44),
              title: Text(p.name),
              subtitle: settings.hasGraduationYears && p.graduationYear != null
                  ? Text(settings.yearLabel(p.graduationYear!))
                  : null,
              trailing: const Icon(Icons.chevron_right, size: 20),
              onTap: () {
                final router = GoRouter.of(context);
                Navigator.pop(context);
                unawaited(router.push(Routes.directorySearch(p.name)));
              },
            ),
        ],
      ),
    );
  }
}

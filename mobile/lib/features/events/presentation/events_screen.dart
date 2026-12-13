import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/events/data/events_repository.dart';
import 'package:alumunion_app/features/events/domain/event_models.dart';
import 'package:alumunion_app/features/events/presentation/event_tile.dart';
import 'package:alumunion_app/features/events/presentation/events_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

enum _View { upcoming, going, past }

class EventsScreen extends ConsumerStatefulWidget {
  const EventsScreen({super.key});

  @override
  ConsumerState<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends ConsumerState<EventsScreen> {
  _View _view = _View.upcoming;

  EventListKind get _kind => _view == _View.past ? EventListKind.past : EventListKind.upcoming;

  Future<void> _refresh() async {
    ref
      ..invalidate(myRsvpsProvider)
      ..invalidate(eventListProvider(_kind));
    await ref.read(eventListProvider(_kind).future);
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(eventListProvider(_kind));
    final rsvps = ref.watch(myRsvpsProvider).value ?? const {};

    return Scaffold(
      appBar: AppBar(title: const Text('Events')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.md),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<_View>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: _View.upcoming, label: Text('Upcoming')),
                  ButtonSegment(value: _View.going, label: Text('Going')),
                  ButtonSegment(value: _View.past, label: Text('Past')),
                ],
                selected: {_view},
                onSelectionChanged: (v) => setState(() => _view = v.first),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator.adaptive(
              onRefresh: _refresh,
              child: switch (list) {
                AsyncValue(:final value?) => _EventList(
                  list: value,
                  view: _view,
                  rsvps: rsvps,
                  onLoadMore: () => ref.read(eventListProvider(_kind).notifier).loadMore(),
                  onSeeUpcoming: () => setState(() => _view = _View.upcoming),
                ),
                AsyncValue(:final error?) => ListView(
                  children: [
                    ErrorState(error: error, onRetry: _refresh, title: "Events couldn't load"),
                  ],
                ),
                _ => const _EventsSkeleton(),
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _EventList extends StatelessWidget {
  const _EventList({
    required this.list,
    required this.view,
    required this.rsvps,
    required this.onLoadMore,
    required this.onSeeUpcoming,
  });

  final PagedList<AlumniEvent> list;
  final _View view;
  final Map<String, EventRsvp> rsvps;
  final VoidCallback onLoadMore;
  final VoidCallback onSeeUpcoming;

  @override
  Widget build(BuildContext context) {
    final events = view == _View.going
        ? list.items.where((e) => rsvps.containsKey(e.id)).toList()
        : list.items;

    if (events.isEmpty) {
      return ListView(
        children: [
          switch (view) {
            _View.upcoming => const EmptyState(
              icon: Icons.event_outlined,
              title: 'No upcoming events',
              message: 'New events show here as soon as they are announced.',
            ),
            _View.going => EmptyState(
              icon: Icons.event_available_outlined,
              title: "You haven't joined any events",
              message: 'Events you RSVP to show here, so you can find them quickly.',
              action: 'See upcoming events',
              onAction: onSeeUpcoming,
            ),
            _View.past => const EmptyState(icon: Icons.history, title: 'No past events yet'),
          },
        ],
      );
    }

    // Grouped by month, so a long list reads like a calendar.
    final groups = <String, List<AlumniEvent>>{};
    for (final e in events) {
      groups.putIfAbsent(_month(e.startDate), () => []).add(e);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.lg),
      children: [
        for (final entry in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: Gap.sm, bottom: Gap.sm),
            child: Text(entry.key, style: Theme.of(context).textTheme.labelSmall),
          ),
          PanelList(
            children: [
              for (final e in entry.value)
                EventTile(
                  event: e,
                  going: rsvps.containsKey(e.id),
                  onTap: () => context.push(Routes.event(e.id)),
                ),
            ],
          ),
          const SizedBox(height: Gap.md),
        ],
        if (view != _View.going) LoadMoreFooter(list: list, onLoadMore: onLoadMore),
      ],
    );
  }

  /// "MARCH", or "MARCH 2028" outside this year.
  static String _month(DateTime d) {
    final local = d.toLocal();
    final pattern = local.year == DateTime.now().year ? 'MMMM' : 'MMMM y';
    return DateFormat(pattern).format(local).toUpperCase();
  }
}

class _EventsSkeleton extends StatelessWidget {
  const _EventsSkeleton();

  @override
  Widget build(BuildContext context) => ListView(
    physics: const NeverScrollableScrollPhysics(),
    padding: const EdgeInsets.symmetric(horizontal: Gap.page),
    children: const [
      SkeletonScope(
        label: 'Loading events',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: Gap.sm),
            Skeleton(width: 90, height: 12),
            SizedBox(height: Gap.sm),
            PanelList(
              children: [
                SkeletonRow(leadingSize: 48),
                SkeletonRow(leadingSize: 48),
                SkeletonRow(leadingSize: 48),
              ],
            ),
          ],
        ),
      ),
    ],
  );
}

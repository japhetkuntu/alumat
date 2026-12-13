import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/directory/presentation/member_tile.dart';
import 'package:alumunion_app/features/events/data/events_repository.dart';
import 'package:alumunion_app/features/events/presentation/event_tile.dart';
import 'package:alumunion_app/features/events/presentation/events_providers.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:alumunion_app/features/home/presentation/community_switcher.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:alumunion_app/features/news/presentation/news_providers.dart';
import 'package:alumunion_app/features/news/presentation/news_tile.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_bell.dart';
import 'package:alumunion_app/features/notifications/presentation/notifications_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref
      ..invalidate(communitySettingsProvider)
      ..invalidate(myProfileProvider)
      ..invalidate(membershipStatusProvider)
      ..invalidate(unpaidDuesProvider)
      ..invalidate(contributionSummaryProvider)
      ..invalidate(homeFeedProvider)
      ..invalidate(myRsvpsProvider)
      ..invalidate(eventListProvider(EventListKind.upcoming))
      ..invalidate(newsListProvider)
      ..invalidate(unreadNotificationsProvider);
    await ref.read(myProfileProvider.future).catchError((_) => const MemberProfile(id: ''));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider).value?.current;
    if (session == null) return const SizedBox.shrink();
    final settingsAsync = ref.watch(communitySettingsProvider);
    final settings = settingsAsync.orDefault;
    // Until the community's settings arrive, which sections to show is unknown: showing them all
    // and then removing some would flicker and load what is switched off.
    final settled = settingsAsync.hasValue || settingsAsync.hasError;
    final profile = ref.watch(myProfileProvider);
    final theme = Theme.of(context);
    final firstName = profile.value?.firstName ?? session.member.firstName;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: Gap.page - 4,
        title: CommunitySwitcherButton(institution: session.institution),
        actions: const [
          NotificationBell(),
          SizedBox(width: Gap.xs),
        ],
      ),
      body: RefreshIndicator.adaptive(
        onRefresh: () => _refresh(ref),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
          children: [
            Text(
              DateFormat('EEEE d MMMM').format(DateTime.now()),
              style: theme.textTheme.labelSmall,
            ),
            const SizedBox(height: Gap.xs),
            Text(
              firstName.isEmpty ? 'Welcome back' : 'Welcome back, $firstName',
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: Gap.lg),
            _MembershipCard(settings: settings, settled: settled),
            if (!settled)
              const Padding(
                padding: EdgeInsets.only(top: Gap.xl),
                child: SkeletonScope(child: PanelList(children: [SkeletonRow(), SkeletonRow()])),
              )
            else ...[
              if (settings.has(Feature.contributions)) const _DuesToPay(),
              const SizedBox(height: Gap.xl),
              _Figures(settings: settings),
              if (settings.has(Feature.events)) const _UpcomingEvents(),
              const _NewPeople(),
              if (settings.has(Feature.news)) const _LatestNews(),
            ],
          ],
        ),
      ),
    );
  }
}

/// Who the member is in this community, and whether their membership is in good standing.
class _MembershipCard extends ConsumerWidget {
  const _MembershipCard({required this.settings, required this.settled});

  final CommunitySettings settings;
  final bool settled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final profile = ref.watch(myProfileProvider);
    final status = settled && settings.has(Feature.contributions)
        ? ref.watch(membershipStatusProvider).value
        : null;

    final p = profile.value;
    if (p == null) {
      if (profile.hasError) {
        return Panel(
          child: ErrorState(
            error: profile.error!,
            title: "Your membership details couldn't load",
            onRetry: () => ref.invalidate(myProfileProvider),
          ),
        );
      }
      return const SkeletonScope(
        child: Panel(
          child: Row(
            children: [
              Skeleton(width: 52, height: 52),
              SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Skeleton(width: 160, height: 18),
                    SizedBox(height: Gap.sm),
                    Skeleton(width: 110),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final year = settings.hasGraduationYears && p.graduationYear != null && p.graduationYear! > 0
        ? settings.yearLabel(p.graduationYear!)
        : null;
    final pending = p.status == 'Pending';
    final active = status?.isMembershipActive ?? p.status == 'Active';

    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(Gap.lg),
            child: Row(
              children: [
                PersonAvatar(name: p.fullName, photoUrl: p.profilePictureUrl, size: 52),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.fullName, style: theme.textTheme.titleLarge?.copyWith(fontSize: 18)),
                      if (year != null || (p.program ?? '').isNotEmpty)
                        Text(
                          [?year, if ((p.program ?? '').isNotEmpty) p.program!].join(' · '),
                          style: theme.textTheme.bodySmall,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
            child: Row(
              children: [
                Expanded(
                  child: _CardFact(
                    label: 'Member number',
                    value: (p.memberNumber ?? '').isEmpty ? 'Not assigned yet' : p.memberNumber!,
                  ),
                ),
                if (pending)
                  const Tag('Awaiting approval', tone: TagTone.warning)
                else if (active)
                  const Tag('Active member', tone: TagTone.success)
                else
                  const Tag('Not active', tone: TagTone.warning),
              ],
            ),
          ),
          if (status != null && status.hasArrears && status.arrearsYears.isNotEmpty) ...[
            const Divider(height: 1),
            Container(
              color: const Color(0x14F59E0B),
              padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
              child: Text(
                'Dues unpaid for ${_years(status.arrearsYears)}.',
                style: theme.textTheme.bodySmall?.copyWith(color: AppColors.warningForeground),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _years(List<int> years) {
    final sorted = [...years]..sort();
    if (sorted.length == 1) return '${sorted.single}';
    return '${sorted.sublist(0, sorted.length - 1).join(', ')} and ${sorted.last}';
  }
}

class _CardFact extends StatelessWidget {
  const _CardFact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelSmall),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w500,
            fontFeatures: tabularFigures,
          ),
        ),
      ],
    );
  }
}

/// This year's dues, if unpaid: the one money task most members come to the app for.
class _DuesToPay extends ConsumerWidget {
  const _DuesToPay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dues = ref.watch(unpaidDuesProvider).value ?? const [];
    if (dues.isEmpty) return const SizedBox.shrink();
    final pensioner = ref.watch(myProfileProvider).value?.isPensioner ?? false;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: Gap.md),
      child: PanelList(
        children: [
          for (final c in dues)
            Padding(
              padding: const EdgeInsets.all(Gap.lg),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.title, style: theme.textTheme.titleSmall),
                        const SizedBox(height: 2),
                        Text(
                          '${Format.money(c.amountFor(pensioner: pensioner))} · due ${Format.date(c.deadline)}',
                          style: theme.textTheme.bodySmall?.copyWith(fontFeatures: tabularFigures),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Gap.md),
                  FilledButton(
                    onPressed: () => context.push(Routes.campaign(c.id)),
                    style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
                    child: const Text('Pay'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A few numbers at a glance, in one panel split by hairlines rather than separate cards.
class _Figures extends ConsumerWidget {
  const _Figures({required this.settings});

  final CommunitySettings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final money = settings.has(Feature.contributions);
    final events = settings.has(Feature.events);
    if (!money && !events) return const SizedBox.shrink();

    final summary = money ? ref.watch(contributionSummaryProvider) : null;
    final upcoming = events ? ref.watch(eventListProvider(EventListKind.upcoming)) : null;
    final rsvps = events ? ref.watch(myRsvpsProvider) : null;

    final figures = <_Figure>[
      if (money) ...[
        _Figure(
          'Given this year',
          summary!.whenData((s) => Format.moneyFit(s.totalPaidThisYear)),
          () => context.go(Routes.give),
        ),
        _Figure(
          'Given in total',
          summary.whenData((s) => Format.moneyFit(s.totalPaid)),
          () => context.go(Routes.give),
        ),
      ],
      if (events) ...[
        _Figure(
          'Upcoming events',
          upcoming!.whenData((l) => '${l.totalCount}'),
          () => context.go(Routes.events),
        ),
        _Figure(
          'Events you joined',
          rsvps!.whenData((r) => '${r.length}'),
          () => context.go(Routes.events),
        ),
      ],
    ];

    final rows = <List<_Figure>>[
      for (var i = 0; i < figures.length; i += 2)
        figures.sublist(i, (i + 2).clamp(0, figures.length)),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.xl),
      child: Panel(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (var r = 0; r < rows.length; r++) ...[
              if (r > 0) const Divider(height: 1),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var c = 0; c < rows[r].length; c++) ...[
                      if (c > 0) const VerticalDivider(width: 1),
                      Expanded(child: _FigureCell(figure: rows[r][c])),
                    ],
                    if (rows[r].length == 1) const Expanded(child: SizedBox()),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Figure {
  const _Figure(this.label, this.value, this.onTap);

  final String label;
  final AsyncValue<String> value;
  final VoidCallback onTap;
}

class _FigureCell extends StatelessWidget {
  const _FigureCell({required this.figure});

  final _Figure figure;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = figure.value;
    return InkWell(
      onTap: figure.onTap,
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(figure.label, style: theme.textTheme.labelSmall),
            const SizedBox(height: 6),
            switch (value) {
              AsyncValue(:final value?) => Text(
                value,
                style: theme.textTheme.titleLarge?.copyWith(fontFeatures: tabularFigures),
                maxLines: 1,
              ),
              AsyncValue(hasError: true) => Text('—', style: theme.textTheme.titleLarge),
              _ => const SkeletonScope(child: Skeleton(width: 70, height: 24)),
            },
          ],
        ),
      ),
    );
  }
}

class _UpcomingEvents extends ConsumerWidget {
  const _UpcomingEvents();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(eventListProvider(EventListKind.upcoming));
    final rsvps = ref.watch(myRsvpsProvider).value ?? const {};
    final events = list.value?.items.take(3).toList() ?? const [];
    if (list.hasValue && events.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            'Upcoming events',
            action: 'See all',
            onAction: () => context.go(Routes.events),
          ),
          if (list.hasError && !list.hasValue)
            Panel(
              child: ErrorState(
                error: list.error!,
                title: "Events couldn't load",
                onRetry: () => ref.invalidate(eventListProvider(EventListKind.upcoming)),
              ),
            )
          else if (!list.hasValue)
            const SkeletonScope(
              child: PanelList(
                children: [SkeletonRow(leadingSize: 48), SkeletonRow(leadingSize: 48)],
              ),
            )
          else
            PanelList(
              children: [
                for (final e in events)
                  EventTile(
                    event: e,
                    going: rsvps.containsKey(e.id),
                    onTap: () => context.push(Routes.event(e.id)),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// New faces and recognition among the member's people.
class _NewPeople extends ConsumerWidget {
  const _NewPeople();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(homeFeedProvider).value ?? const [];
    final settings = ref.watch(communitySettingsProvider).orDefault;
    final items = feed
        .where((i) => i.kind == FeedKind.memberJoined || i.kind == FeedKind.spotlight)
        .take(5)
        .toList();
    if (items.isEmpty) return const SizedBox.shrink();
    final directory = settings.has(Feature.directory);

    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            'New in your community',
            action: directory ? 'Directory' : null,
            onAction: directory ? () => context.push(Routes.directory) : null,
          ),
          PanelList(
            children: [
              for (final item in items)
                MemberTile(
                  name: item.personName,
                  photoUrl: item.personPhotoUrl,
                  line1: _what(item, settings),
                  trailing: Text(
                    Format.ago(item.occurredAt),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  onTap: item.kind == FeedKind.spotlight && item.entityId != null
                      ? () => context.push(Routes.spotlight(item.entityId!))
                      : directory
                      ? () => context.push(Routes.directorySearch(item.personName))
                      : null,
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _what(FeedItem item, CommunitySettings settings) {
    if (item.kind == FeedKind.spotlight) {
      return item.title == null ? 'Featured in a spotlight' : 'Spotlight: ${item.title}';
    }
    final year = item.personGraduationYear;
    if (item.sameYearGroup) return 'Joined · from your year';
    if (year != null && year > 0 && settings.hasGraduationYears) {
      return 'Joined · ${settings.yearLabel(year)}';
    }
    return 'Joined';
  }
}

class _LatestNews extends ConsumerWidget {
  const _LatestNews();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final news = ref.watch(newsListProvider).value?.items.take(2).toList() ?? const [];
    if (news.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader('Latest news', action: 'See all', onAction: () => context.push(Routes.news)),
        PanelList(
          children: [
            for (final post in news)
              NewsTile(post: post, onTap: () => context.push(Routes.newsPost(post.id))),
          ],
        ),
      ],
    );
  }
}

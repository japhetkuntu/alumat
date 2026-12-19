import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/fit_text.dart';
import 'package:alumunion_app/core/widgets/member_id.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/reveal.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/badges/badges.dart';
import 'package:alumunion_app/features/directory/presentation/member_tile.dart';
import 'package:alumunion_app/features/events/data/events_repository.dart';
import 'package:alumunion_app/features/events/presentation/event_card.dart';
import 'package:alumunion_app/features/events/presentation/events_providers.dart';
import 'package:alumunion_app/features/give/presentation/campaign_tile.dart';
import 'package:alumunion_app/features/give/presentation/give_providers.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:alumunion_app/features/home/presentation/community_switcher.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:alumunion_app/features/home/presentation/needs_you.dart';
import 'package:alumunion_app/features/home/presentation/quick_actions.dart';
import 'package:alumunion_app/features/introductions/presentation/introductions_providers.dart';
import 'package:alumunion_app/features/news/presentation/news_card.dart';
import 'package:alumunion_app/features/news/presentation/news_providers.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_bell.dart';
import 'package:alumunion_app/features/notifications/presentation/notifications_providers.dart';
import 'package:alumunion_app/features/polls/presentation/polls_providers.dart';
import 'package:flutter/services.dart';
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
      ..invalidate(openCampaignsProvider)
      ..invalidate(eventListProvider(EventListKind.upcoming))
      ..invalidate(newsListProvider)
      ..invalidate(unreadNotificationsProvider)
      ..invalidate(introSummaryProvider)
      ..invalidate(pollsProvider)
      ..invalidate(myBadgesProvider);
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
    // With no connection every section would fail alike: say it once.
    final failure = profile.error;
    final offline = !profile.hasValue && failure is ApiException && failure.offline;

    if (offline) {
      return Scaffold(
        appBar: AppBar(
          titleSpacing: Gap.page - 4,
          title: CommunitySwitcherButton(institution: session.institution),
        ),
        body: RefreshIndicator.adaptive(
          onRefresh: () => _refresh(ref),
          child: ListView(
            children: [ErrorState(error: failure, onRetry: () => unawaited(_refresh(ref)))],
          ),
        ),
      );
    }

    final scheme = theme.colorScheme;
    final on = scheme.onPrimary;
    final top = MediaQuery.paddingOf(context).top;
    final lightText = ThemeData.estimateBrightnessForColor(on) == Brightness.light;

    return Scaffold(
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: (lightText ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
          statusBarColor: Colors.transparent,
        ),
        child: Stack(
          children: [
            RefreshIndicator.adaptive(
              edgeOffset: top,
              onRefresh: () => _refresh(ref),
              child: ListView(
                padding: const EdgeInsets.only(bottom: Gap.xxl),
                children: [
                  _Hero(
                    institution: session.institution,
                    firstName: firstName,
                    settings: settings,
                    settled: settled,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (profile.hasError && !profile.hasValue)
                          Padding(
                            padding: const EdgeInsets.only(bottom: Gap.lg),
                            child: Panel(
                              child: ErrorState(
                                error: profile.error!,
                                title: "Your membership details couldn't load",
                                onRetry: () => ref.invalidate(myProfileProvider),
                              ),
                            ),
                          ),
                        if (!settled)
                          const SkeletonScope(
                            child: PanelList(children: [SkeletonRow(), SkeletonRow()]),
                          )
                        else ...[
                          Reveal(order: 2, child: QuickActions(settings: settings)),
                          Reveal(order: 2, child: NeedsYou(settings: settings)),
                          if (settings.has(Feature.contributions))
                            const Reveal(order: 2, child: _DuesToPay()),
                          if (settings.has(Feature.events))
                            const Reveal(order: 3, child: _UpcomingEvents()),
                          if (settings.has(Feature.contributions))
                            const Reveal(order: 3, child: _Fundraisers()),
                          if (settings.has(Feature.news))
                            const Reveal(order: 4, child: _LatestNews()),
                          Reveal(order: 5, child: _Figures(settings: settings)),
                          const Reveal(order: 6, child: _NewPeople()),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // Keeps the clock and battery readable once the header has scrolled away.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: top,
              child: ColoredBox(color: scheme.primary),
            ),
          ],
        ),
      ),
    );
  }
}

/// The top of Home, in the community's own colour from the very top of the screen: who the member
/// is here, and whether their membership is in good standing. The rest of Home curves up over it.
class _Hero extends ConsumerWidget {
  const _Hero({
    required this.institution,
    required this.firstName,
    required this.settings,
    required this.settled,
  });

  final InstitutionSummary institution;
  final String firstName;
  final CommunitySettings settings;
  final bool settled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final on = scheme.onPrimary;
    final soft = on.withValues(alpha: 0.78);
    final profile = ref.watch(myProfileProvider);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Carries the colour on upwards when the list is pulled past its top.
        Positioned(
          top: -800,
          left: 0,
          right: 0,
          height: 801,
          child: ColoredBox(color: scheme.primary),
        ),
        ColoredBox(
          color: scheme.primary,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: MediaQuery.paddingOf(context).top + Gap.xs),
              Padding(
                padding: const EdgeInsets.only(left: Gap.page - 4, right: Gap.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: CommunitySwitcherButton(institution: institution, color: on),
                      ),
                    ),
                    NotificationBell(color: on),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.page, Gap.lg, Gap.page, Gap.xl),
                child: Reveal(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        DateFormat('EEEE d MMMM').format(DateTime.now()),
                        style: theme.textTheme.labelSmall?.copyWith(color: soft),
                      ),
                      const SizedBox(height: Gap.xs),
                      Text(
                        firstName.isEmpty ? 'Welcome back' : 'Welcome back, $firstName',
                        style: theme.textTheme.headlineMedium?.copyWith(color: on),
                      ),
                      if (profile.value case final p?) ...[
                        const SizedBox(height: Gap.xl),
                        _Membership(profile: p, settings: settings, settled: settled),
                      ] else if (!profile.hasError) ...[
                        const SizedBox(height: Gap.xl),
                        Container(
                          height: 156,
                          decoration: BoxDecoration(
                            color: on.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(Corner.card + 4),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Container(
                height: 28,
                decoration: BoxDecoration(
                  color: theme.scaffoldBackgroundColor,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The member's standing, on a pane of light over the community's colour.
class _Membership extends ConsumerWidget {
  const _Membership({required this.profile, required this.settings, required this.settled});

  final MemberProfile profile;
  final CommunitySettings settings;
  final bool settled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = profile;
    final status0 = settled && settings.has(Feature.contributions)
        ? ref.watch(membershipStatusProvider).value
        : null;

    final year = settings.hasGraduationYears && p.graduationYear != null && p.graduationYear! > 0
        ? settings.yearLabel(p.graduationYear!)
        : null;
    final pending = p.status == 'Pending';
    final active = status0?.isMembershipActive ?? p.status == 'Active';

    // The member's card: the community's own colour, solid, so it is the first thing seen and
    // reads at a glance as "this is mine".
    final scheme = theme.colorScheme;
    final on = scheme.onPrimary;
    final soft = on.withValues(alpha: 0.78);
    final status = pending
        ? 'Awaiting approval'
        : active
        ? 'Active member'
        : 'Not active';

    return Material(
      color: on.withValues(alpha: 0.13),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Corner.card + 4),
        side: BorderSide(color: on.withValues(alpha: 0.14)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        // Only an approved member has a card to show.
        onTap: p.status == 'Active' ? () => context.push(Routes.memberCard) : null,
        child: _content(theme, p, status0, on, soft, status, year),
      ),
    );
  }

  Widget _content(
    ThemeData theme,
    MemberProfile p,
    MembershipStatus? status0,
    Color on,
    Color soft,
    String status,
    String? year,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xl, Gap.xl, Gap.lg),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: on.withValues(alpha: 0.5), width: 2),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: PersonAvatar(name: p.fullName, photoUrl: p.profilePictureUrl, size: 56),
                ),
              ),
              const SizedBox(width: Gap.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.fullName,
                      style: theme.textTheme.titleLarge?.copyWith(color: on, fontSize: 21),
                    ),
                    if (year != null || (p.program ?? '').isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        [?year, if ((p.program ?? '').isNotEmpty) p.program!].join(' · '),
                        style: theme.textTheme.bodyMedium?.copyWith(color: soft),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, Gap.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Member number',
                      style: theme.textTheme.labelSmall?.copyWith(color: soft),
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: on.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(Corner.small),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      child: Text(
                        status,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: on,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.xs),
              if ((p.memberNumber ?? '').isEmpty)
                Text(
                  'Not assigned yet',
                  style: theme.textTheme.titleMedium?.copyWith(color: on, fontSize: 18),
                )
              else
                MemberIdText(
                  p.memberNumber!,
                  style: theme.textTheme.titleMedium!.copyWith(
                    color: on,
                    fontSize: 18,
                    fontFeatures: tabularFigures,
                  ),
                ),
            ],
          ),
        ),
        if (status0 != null && status0.hasArrears && status0.arrearsYears.isNotEmpty)
          ColoredBox(
            color: Colors.black.withValues(alpha: 0.18),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.xl, vertical: Gap.md),
              child: Text(
                'Dues unpaid for ${_years(status0.arrearsYears)}.',
                style: theme.textTheme.bodySmall?.copyWith(color: on),
              ),
            ),
          ),
        if (p.status == 'Active')
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.lg, Gap.lg),
            child: Row(
              children: [
                Icon(Icons.qr_code_2_rounded, size: 20, color: on),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Text(
                    'Show my member card',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: on,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right, size: 20, color: on),
              ],
            ),
          ),
      ],
    );
  }

  static String _years(List<int> years) {
    final sorted = [...years]..sort();
    if (sorted.length == 1) return '${sorted.single}';
    return '${sorted.sublist(0, sorted.length - 1).join(', ')} and ${sorted.last}';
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
      child: Column(
        children: [
          for (final c in dues)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.md),
              child: Panel(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(c.title, style: theme.textTheme.bodySmall),
                          const SizedBox(height: 2),
                          FitText(
                            Format.money(c.amountFor(pensioner: pensioner)),
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontFeatures: tabularFigures,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(deadlineLabel(c), style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    const SizedBox(width: Gap.md),
                    FilledButton(
                      onPressed: () => context.push(Routes.campaign(c.id)),
                      style: FilledButton.styleFrom(minimumSize: const Size(96, 48)),
                      child: const Text('Pay'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A few numbers at a glance, each its own tile and each a way into the screen it counts.
class _Figures extends ConsumerWidget {
  const _Figures({required this.settings});

  final CommunitySettings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final money = settings.has(Feature.contributions);
    if (!money) return const SizedBox.shrink();

    final summary = ref.watch(contributionSummaryProvider);

    // Two "GH₵0.00 given" tiles tell a member nothing and read as a telling-off: they appear once
    // there is something to show. The dues and fundraisers above are the way in until then.
    final hasGiven = (summary.value?.totalPaid ?? 0) > 0;

    final figures = <_Figure>[
      if (hasGiven) ...[
        _Figure(
          'Given this year',
          summary.whenData((s) => s.totalPaidThisYear),
          Format.moneyFit,
          () => context.go(Routes.give),
        ),
        _Figure(
          'Given in total',
          summary.whenData((s) => s.totalPaid),
          Format.moneyFit,
          () => context.go(Routes.give),
        ),
      ],
    ];

    if (figures.isEmpty) return const SizedBox.shrink();

    final rows = <List<_Figure>>[
      for (var i = 0; i < figures.length; i += 2)
        figures.sublist(i, (i + 2).clamp(0, figures.length)),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.xl),
      child: Column(
        children: [
          for (var r = 0; r < rows.length; r++)
            Padding(
              padding: EdgeInsets.only(top: r == 0 ? 0 : Gap.md),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var c = 0; c < rows[r].length; c++) ...[
                      if (c > 0) const SizedBox(width: Gap.md),
                      Expanded(child: _FigureCell(figure: rows[r][c])),
                    ],
                    if (rows[r].length == 1) const Expanded(child: SizedBox()),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Figure {
  const _Figure(this.label, this.value, this.format, this.onTap);

  final String label;
  final AsyncValue<num> value;
  final String Function(num value) format;
  final VoidCallback onTap;
}

class _FigureCell extends StatelessWidget {
  const _FigureCell({required this.figure});

  final _Figure figure;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = figure.value;
    return Panel(
      onTap: figure.onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          switch (value) {
            AsyncValue(:final value?) => CountUp(
              value,
              format: figure.format,
              style: theme.textTheme.headlineSmall?.copyWith(fontFeatures: tabularFigures),
            ),
            AsyncValue(hasError: true) => Text('—', style: theme.textTheme.headlineSmall),
            _ => const SkeletonScope(child: Skeleton(width: 70, height: 28)),
          },
          const SizedBox(height: 4),
          Text(figure.label, style: theme.textTheme.labelSmall),
        ],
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
    final events = list.value?.items.take(6).toList() ?? const [];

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
          else if (events.isEmpty)
            const EmptyNote(
              icon: Icons.event_rounded,
              text: 'No events coming up. When your community plans one, it shows here.',
            )
          else
            LayoutBuilder(
              builder: (context, box) {
                // Wide enough to read, narrow enough that the next one peeks in and invites a swipe.
                final width = events.length == 1 ? box.maxWidth : box.maxWidth * 0.8;
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (i, e) in events.indexed)
                        Padding(
                          padding: EdgeInsets.only(left: i == 0 ? 0 : Gap.md),
                          child: SizedBox(
                            width: width,
                            child: EventCard(
                              event: e,
                              going: rsvps.containsKey(e.id),
                              onTap: () => context.push(Routes.event(e.id)),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

/// Fundraisers still taking gifts. With none, or if they can't load, Home says nothing: dues have their own place above.
class _Fundraisers extends ConsumerWidget {
  const _Fundraisers();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(openCampaignsProvider).value ?? const [];
    final fundraisers = all.where((c) => !c.isMembershipCampaign && !c.ended).take(6).toList();
    if (fundraisers.isEmpty) return const SizedBox.shrink();
    final paid =
        ref.watch(contributionSummaryProvider).value?.paidCampaignIds.toSet() ?? const <String>{};
    final latest = ref.watch(latestPaymentByCampaignProvider);
    final pensioner = ref.watch(myProfileProvider).value?.isPensioner ?? false;

    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader('Fundraisers', action: 'See all', onAction: () => context.go(Routes.give)),
          LayoutBuilder(
            builder: (context, box) {
              // As with events: the next one peeks in and invites a swipe.
              final width = fundraisers.length == 1 ? box.maxWidth : box.maxWidth * 0.8;
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, c) in fundraisers.indexed)
                      Padding(
                        padding: EdgeInsets.only(left: i == 0 ? 0 : Gap.md),
                        child: SizedBox(
                          width: width,
                          child: CampaignTile(
                            campaign: c,
                            amount: c.amountFor(pensioner: pensioner),
                            tag: paymentTag(c, latest[c.id], paid: paid.contains(c.id)),
                            onTap: () => context.push(Routes.campaign(c.id)),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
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
    final list = ref.watch(newsListProvider).value;
    if (list == null) return const SizedBox.shrink();
    final news = list.items.take(6).toList();
    if (news.isEmpty) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader('Latest news'),
          EmptyNote(
            icon: Icons.campaign_rounded,
            text: 'No news yet. Announcements from your community show here.',
          ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            'Latest news',
            action: 'See all',
            onAction: () => context.push(Routes.news),
          ),
          LayoutBuilder(
            builder: (context, box) {
              // As with events: the next one peeks in and invites a swipe.
              final width = news.length == 1 ? box.maxWidth : box.maxWidth * 0.8;
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, post) in news.indexed)
                      Padding(
                        padding: EdgeInsets.only(left: i == 0 ? 0 : Gap.md),
                        child: SizedBox(
                          width: width,
                          child: NewsCard(
                            post: post,
                            onTap: () => context.push(Routes.newsPost(post.id)),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

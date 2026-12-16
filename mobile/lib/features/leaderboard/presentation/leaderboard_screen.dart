import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/fit_text.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:alumunion_app/features/leaderboard/domain/leaderboard_models.dart';
import 'package:alumunion_app/features/leaderboard/presentation/leaderboard_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// How the year groups compare: dues paid this year, then giving, with events alongside.
class LeaderboardScreen extends ConsumerWidget {
  const LeaderboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final board = ref.watch(leaderboardProvider);
    final settings = ref.watch(communitySettingsProvider).orDefault;
    final myYear = ref.watch(myProfileProvider).value?.graduationYear;
    Future<void> refresh() async {
      ref.invalidate(leaderboardProvider);
      await ref.read(leaderboardProvider.future);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Leaderboard')),
      body: RefreshIndicator.adaptive(
        onRefresh: refresh,
        child: switch (board) {
          AsyncValue(:final value?) when value.isEmpty => ListView(
            children: const [
              EmptyState(
                scene: Scene.leaderboard,
                steps: [
                  'Pay your dues or give to a fundraiser',
                  'Come to events',
                  'Your year group climbs as classmates do the same',
                ],
                title: 'No one to rank yet',
                message:
                    'Year groups are ranked once members pay dues, give and come to events. '
                    'Only members who gave their year are counted.',
              ),
            ],
          ),
          AsyncValue(:final value?) => _Board(standings: value, settings: settings, myYear: myYear),
          AsyncValue(:final error?) => ListView(
            children: [
              ErrorState(error: error, title: "The leaderboard couldn't load", onRetry: refresh),
            ],
          ),
          _ => const _BoardSkeleton(),
        },
      ),
    );
  }
}

class _Board extends StatelessWidget {
  const _Board({required this.standings, required this.settings, required this.myYear});

  final List<YearGroupStanding> standings;
  final CommunitySettings settings;
  final int? myYear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mine = standings.indexWhere((s) => s.yearGroup == myYear);
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
      children: [
        Text(
          "Ranked by the share of each year's members who have paid this year's dues, "
          'then by what they have given.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: Gap.lg),
        if (mine >= 0) ...[
          _YourYear(
            standing: standings[mine],
            rank: mine + 1,
            of: standings.length,
            settings: settings,
          ),
          const SizedBox(height: Gap.xl),
        ],
        SectionHeader('All years', subtitle: '${standings.length} ranked'),
        PanelList(
          children: [
            for (final (i, s) in standings.indexed)
              _StandingRow(
                standing: s,
                rank: i + 1,
                settings: settings,
                mine: s.yearGroup == myYear,
              ),
          ],
        ),
        const SizedBox(height: Gap.md),
        Text(
          "A year's total giving shows once at least three of its members have given, "
          "so no one's own giving is on show.",
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// The member's own year, up top, with all three numbers spelled out.
class _YourYear extends StatelessWidget {
  const _YourYear({
    required this.standing,
    required this.rank,
    required this.of,
    required this.settings,
  });

  final YearGroupStanding standing;
  final int rank;
  final int of;
  final CommunitySettings settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = standing;
    final given = s.totalContributed;
    return Semantics(
      container: true,
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Your year', style: theme.textTheme.labelMedium),
            const SizedBox(height: Gap.xs),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: Format.ordinal(rank), style: theme.textTheme.headlineMedium),
                  TextSpan(text: '  of $of', style: theme.textTheme.titleMedium),
                ],
              ),
            ),
            Text(settings.yearLabel(s.yearGroup), style: theme.textTheme.bodyMedium),
            const SizedBox(height: Gap.lg),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _Figure(
                    value: s.rateLabel,
                    label: '${s.membershipPaidCount} of ${s.totalMembers} paid dues',
                  ),
                ),
                Expanded(
                  child: _Figure(
                    value: given == null ? '—' : Format.moneyWhole(given),
                    label: given == null ? 'Given, too few to show' : 'Given in all',
                  ),
                ),
                Expanded(
                  child: _Figure(
                    value: '${s.eventAttendanceCount}',
                    label: s.eventAttendanceCount == 1 ? 'Event RSVP' : 'Event RSVPs',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: Gap.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FitText(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _StandingRow extends StatelessWidget {
  const _StandingRow({
    required this.standing,
    required this.rank,
    required this.settings,
    required this.mine,
  });

  final YearGroupStanding standing;
  final int rank;
  final CommunitySettings settings;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = standing;
    final given = s.totalContributed;
    const tabular = [FontFeature.tabularFigures()];
    final members = s.totalMembers == 1 ? '1 member' : '${s.totalMembers} members';
    final events = s.eventAttendanceCount == 1 ? '1 RSVP' : '${s.eventAttendanceCount} RSVPs';
    return Semantics(
      container: true,
      child: Container(
        decoration: mine
            ? BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.05),
                border: Border(left: BorderSide(color: theme.colorScheme.primary, width: 3)),
              )
            : null,
        padding: EdgeInsets.fromLTRB(mine ? Gap.lg - 3 : Gap.lg, Gap.md, Gap.lg, Gap.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 36,
              child: Text(
                '$rank',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontFeatures: tabular,
                  color: rank <= 3 ? theme.colorScheme.primary : AppColors.mutedForeground,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: Gap.sm,
                    runSpacing: Gap.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(settings.yearLabel(s.yearGroup), style: theme.textTheme.titleSmall),
                      if (mine) const Tag('Your year', tone: TagTone.brand),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text('$members · $events', style: theme.textTheme.bodySmall),
                  if (given != null)
                    Text('${Format.moneyWhole(given)} given', style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: Gap.md),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  s.rateLabel,
                  style: theme.textTheme.titleMedium?.copyWith(fontFeatures: tabular),
                ),
                Text('paid dues', style: theme.textTheme.labelSmall),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BoardSkeleton extends StatelessWidget {
  const _BoardSkeleton();

  @override
  Widget build(BuildContext context) => SkeletonScope(
    label: 'Loading the leaderboard',
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.lg),
      children: [
        const LoadingCaption(Loading.ranks),
        const SizedBox(height: Gap.lg),
        const Skeleton(),
        const SizedBox(height: Gap.xs),
        const Skeleton(width: 220),
        const SizedBox(height: Gap.xl),
        for (var i = 0; i < 7; i++) ...[
          const Row(
            children: [
              Skeleton(width: 24, height: 20),
              SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Skeleton(width: 120),
                    SizedBox(height: Gap.xs),
                    Skeleton(width: 200),
                  ],
                ),
              ),
              Skeleton(width: 40, height: 20),
            ],
          ),
          const SizedBox(height: Gap.xl),
        ],
      ],
    ),
  );
}

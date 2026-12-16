import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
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

/// What it would take for the year at [index] to move up, in a sentence, or null when there is nothing
/// honest to say (no dues paid anywhere yet, or paying dues alone would not do it).
String? climbNudge(List<YearGroupStanding> standings, int index, String label) {
  if (standings.every((s) => s.membershipPaidCount == 0)) return null;
  if (index == 0) return standings.length > 1 ? '$label is in the lead. Keep it there.' : null;
  final mine = standings[index];
  final above = standings[index - 1];
  for (var more = 1; more <= mine.totalMembers - mine.membershipPaidCount; more++) {
    // To one decimal place, as the server ranks. A tie is settled by giving, so only a clear pass counts.
    final rate = ((mine.membershipPaidCount + more) / mine.totalMembers * 1000).round() / 10;
    if (rate <= above.membershipRate) continue;
    final ahead = standings.where((s) => s != mine && s.membershipRate >= rate).length;
    final who = more == 1 ? '1 more classmate pays their' : '$more more classmates pay their';
    return 'If $who dues, $label moves up to ${Format.ordinal(ahead + 1)}.';
  }
  return null;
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
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
            children: [
              Text(
                "Ranked by the share of each year's members who have paid this year's dues, "
                'then by what they have given.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: Gap.lg),
              if (standings.length >= 3) ...[
                _Podium(top: standings.sublist(0, 3), settings: settings, myYear: myYear),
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
          ),
        ),
        if (mine >= 0) _YourYear(standings: standings, index: mine, settings: settings),
      ],
    );
  }
}

/// The top three, first in the middle and highest, the way a podium stands.
class _Podium extends StatelessWidget {
  const _Podium({required this.top, required this.settings, required this.myYear});

  final List<YearGroupStanding> top;
  final CommunitySettings settings;
  final int? myYear;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      // The same three years head the list below, which is what a screen reader should read.
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: still ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 900),
        builder: (_, t, _) => Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (place, height, start) in const [
              (2, 108.0, 0.15),
              (1, 144.0, 0.3),
              (3, 84.0, 0.0),
            ]) ...[
              if (place != 2) const SizedBox(width: Gap.sm),
              Expanded(
                child: _Step(
                  standing: top[place - 1],
                  place: place,
                  height: height,
                  grown: Interval(start, start + 0.7, curve: Curves.easeOutBack).transform(t),
                  settings: settings,
                  mine: top[place - 1].yearGroup == myYear,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.standing,
    required this.place,
    required this.height,
    required this.grown,
    required this.settings,
    required this.mine,
  });

  final YearGroupStanding standing;
  final int place;
  final double height;
  final double grown;
  final CommunitySettings settings;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final first = place == 1;
    final on = first ? theme.colorScheme.onPrimary : primary;
    return Column(
      children: [
        if (first) const Icon(Icons.emoji_events_rounded, size: 34, color: Color(0xFFE5A93C)),
        const SizedBox(height: Gap.xs),
        Text(
          settings.yearLabel(standing.yearGroup),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
        Text(
          mine ? 'Your year' : '${standing.membershipPaidCount} of ${standing.totalMembers} paid',
          textAlign: TextAlign.center,
          style: theme.textTheme.labelSmall?.copyWith(color: mine ? primary : null),
        ),
        const SizedBox(height: Gap.sm),
        Container(
          height: height * grown,
          width: double.infinity,
          clipBehavior: Clip.hardEdge,
          decoration: BoxDecoration(
            color: first ? primary : primary.withValues(alpha: place == 2 ? 0.2 : 0.12),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(Corner.card)),
          ),
          child: OverflowBox(
            alignment: Alignment.topCenter,
            minHeight: height,
            maxHeight: height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.xs, vertical: Gap.sm),
              child: Column(
                children: [
                  Text(
                    '$place',
                    textScaler: TextScaler.noScaling,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: on,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      standing.rateLabel,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: on,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The member's own year, pinned under the board: where it stands and what would move it up.
class _YourYear extends StatelessWidget {
  const _YourYear({required this.standings, required this.index, required this.settings});

  final List<YearGroupStanding> standings;
  final int index;
  final CommunitySettings settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final on = theme.colorScheme.onPrimary;
    final s = standings[index];
    final label = settings.yearLabel(s.yearGroup);
    final nudge = climbNudge(standings, index, label);
    return Semantics(
      container: true,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(Gap.md, 0, Gap.md, Gap.md),
        padding: const EdgeInsets.all(Gap.lg),
        decoration: BoxDecoration(
          color: theme.colorScheme.primary,
          borderRadius: BorderRadius.circular(Corner.card),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: Format.ordinal(index + 1),
                        style: theme.textTheme.headlineSmall?.copyWith(color: on),
                      ),
                      TextSpan(
                        text: '  of ${standings.length}',
                        style: theme.textTheme.bodyMedium?.copyWith(color: on),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Gap.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        label,
                        textAlign: TextAlign.end,
                        style: theme.textTheme.titleSmall?.copyWith(color: on),
                      ),
                      Text(
                        '${s.membershipPaidCount} of ${s.totalMembers} paid dues',
                        textAlign: TextAlign.end,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: on.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (nudge != null) ...[
              const SizedBox(height: Gap.sm),
              Text(nudge, style: theme.textTheme.bodySmall?.copyWith(color: on)),
            ],
          ],
        ),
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

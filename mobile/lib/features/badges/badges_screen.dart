import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/pressable.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/features/badges/badge_medal.dart';
import 'package:alumunion_app/features/badges/badge_unlock.dart';
import 'package:alumunion_app/features/badges/badges.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Every badge there is to earn here: the member's own in colour, the rest with how to get them.
class BadgesScreen extends ConsumerWidget {
  const BadgesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final badges = ref.watch(myBadgesProvider);
    final settings = ref.watch(communitySettingsProvider).orDefault;
    // Without it (an older server) every badge is listed, with no bars.
    final progress = {
      for (final p in ref.watch(badgeProgressProvider).value ?? <BadgeProgress>[]) p.type: p,
    };
    Future<void> refresh() async {
      ref
        ..invalidate(myBadgesProvider)
        ..invalidate(badgeProgressProvider);
      await ref.read(myBadgesProvider.future);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Badges')),
      body: RefreshIndicator.adaptive(
        onRefresh: refresh,
        child: switch (badges) {
          AsyncValue(:final value?) => _grid(context, value, settings, progress),
          AsyncValue(:final error?) => ListView(
            children: [
              ErrorState(error: error, title: "Your badges couldn't load", onRetry: refresh),
            ],
          ),
          _ => ListView(
            padding: const EdgeInsets.all(Gap.page),
            children: const [LoadingState(Loading.ranks, count: 3)],
          ),
        },
      ),
    );
  }

  Widget _grid(
    BuildContext context,
    List<EarnedBadge> mine,
    CommunitySettings settings,
    Map<String, BadgeProgress> progress,
  ) {
    final theme = Theme.of(context);
    final earned = {for (final b in mine) b.type: b};
    // Theirs first, newest first; then what can still be earned here.
    // Those closest to being earned lead, so there is always a next one in sight.
    final locked = [
      for (final k in badgeKinds)
        if (!earned.containsKey(k.type) &&
            (k.feature == null || settings.has(k.feature!)) &&
            (progress.isEmpty || progress.containsKey(k.type)))
          k,
    ];
    double nearness(BadgeKind k) => progress[k.type]?.fraction ?? 0;
    final order = {for (final (i, k) in locked.indexed) k.type: i};
    locked.sort((a, b) {
      final by = nearness(b).compareTo(nearness(a));
      return by != 0 ? by : order[a.type]!.compareTo(order[b.type]!);
    });
    final kinds = [for (final b in mine) badgeKind(b.type), ...locked];
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mine.isEmpty
                    ? 'Your first badge is waiting'
                    : '${mine.length} of ${kinds.length} earned',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: Gap.xs),
              Text(
                mine.isEmpty
                    ? 'Tap any of them to see how to get it.'
                    : mine.length == kinds.length
                    ? 'You have every one of them.'
                    : 'Tap a grey one to see how to get it.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: Gap.md),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: kinds.isEmpty ? 0 : mine.length / kinds.length),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: 8,
                    backgroundColor: AppColors.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Gap.lg),
        LayoutBuilder(
          builder: (context, box) {
            final columns = box.maxWidth >= 520 ? 3 : 2;
            final width = (box.maxWidth - (columns - 1) * Gap.md) / columns;
            return Wrap(
              spacing: Gap.md,
              runSpacing: Gap.md,
              children: [
                for (final k in kinds)
                  SizedBox(
                    width: width,
                    child: _Tile(kind: k, badge: earned[k.type], progress: progress[k.type]),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.kind, required this.badge, this.progress});

  final BadgeKind kind;
  final EarnedBadge? badge;
  final BadgeProgress? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locked = badge == null;
    // A bar only where there is a count worth showing: "0 of 1" says nothing that "Not yet" doesn't.
    final count = locked && progress != null && progress!.target > 1 ? progress : null;
    return Semantics(
      button: true,
      label: '${kind.title}, ${locked ? 'not earned yet' : 'earned'}',
      excludeSemantics: true,
      child: Pressable(
        child: Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(Corner.sheet),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => showBadgeSheet(context, kind, badge),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Gap.md, Gap.xl, Gap.md, Gap.lg),
              child: Column(
                children: [
                  BadgeMedal(kind, size: 104, locked: locked),
                  const SizedBox(height: Gap.md),
                  Text(
                    kind.title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: locked ? AppColors.mutedForeground : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    count != null
                        ? '${count.current} of ${count.target}'
                        : locked
                        ? 'Not yet'
                        : Format.date(badge!.earnedAt),
                    style: theme.textTheme.labelSmall,
                  ),
                  if (count != null) ...[
                    const SizedBox(height: Gap.sm),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: count.fraction,
                        minHeight: 6,
                        backgroundColor: AppColors.muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One badge up close: to show off if it is theirs, or how to get it if not.
Future<void> showBadgeSheet(BuildContext context, BadgeKind kind, EarnedBadge? badge) {
  HapticFeedback.selectionClick().ignore();
  final router = GoRouter.of(context);
  final picture = GlobalKey();
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) {
      final theme = Theme.of(context);
      final route = kind.route;
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          Gap.xl,
          0,
          Gap.xl,
          Gap.xl + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (badge != null)
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(Corner.sheet),
                  child: RepaintBoundary(key: picture, child: BadgePicture(kind)),
                ),
              )
            else ...[
              Center(child: BadgeMedal(kind, size: 160, locked: true)),
              const SizedBox(height: Gap.lg),
              Text(kind.title, textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
            ],
            const SizedBox(height: Gap.lg),
            Text(
              badge == null ? kind.how : '${kind.earned}\n${Format.date(badge.earnedAt)}',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.mutedForeground),
            ),
            const SizedBox(height: Gap.xl),
            if (badge != null)
              ShareBadgeButton(kind: kind, picture: picture)
            else if (route != null)
              FilledButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  if (Routes.tabs.contains(route)) {
                    router.go(route);
                  } else {
                    router.push(route).ignore();
                  }
                },
                child: Text(kind.action!),
              ),
          ],
        ),
      );
    },
  );
}

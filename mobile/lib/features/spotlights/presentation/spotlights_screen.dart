import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/spotlights/domain/spotlight_models.dart';
import 'package:alumunion_app/features/spotlights/presentation/spotlight_card.dart';
import 'package:alumunion_app/features/spotlights/presentation/spotlights_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Members' stories: the published ones, and the member's own with where each stands.
class SpotlightsScreen extends ConsumerStatefulWidget {
  const SpotlightsScreen({this.yours = false, super.key});

  /// Open on the member's own submissions.
  final bool yours;

  @override
  ConsumerState<SpotlightsScreen> createState() => _SpotlightsScreenState();
}

class _SpotlightsScreenState extends ConsumerState<SpotlightsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: 2,
    vsync: this,
    initialIndex: widget.yours ? 1 : 0,
  );

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _share() async {
    final sent = await context.push<bool>(Routes.spotlightShare);
    if (sent ?? false) _tabs.animateTo(1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Spotlights'),
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelStyle: theme.textTheme.labelLarge,
          indicatorColor: theme.colorScheme.primary,
          indicatorSize: TabBarIndicatorSize.tab,
          tabs: const [
            Tab(text: 'Stories'),
            Tab(text: 'Yours'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _StoriesTab(onShare: _share),
          _YoursTab(onShare: _share),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.sm),
          child: FilledButton.icon(
            onPressed: _share,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Share your story'),
          ),
        ),
      ),
    );
  }
}

class _StoriesTab extends ConsumerWidget {
  const _StoriesTab({required this.onShare});

  final VoidCallback onShare;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stories = ref.watch(spotlightListProvider);
    Future<void> refresh() async {
      ref.invalidate(spotlightListProvider);
      await ref.read(spotlightListProvider.future);
    }

    return RefreshIndicator.adaptive(
      onRefresh: refresh,
      child: switch (stories) {
        AsyncValue(:final value?) when value.items.isEmpty => ListView(
          children: [
            EmptyState(
              icon: Icons.star_outline,
              title: 'Spotlights celebrate members',
              message:
                  'Stories of what members have done, from careers to community work. '
                  'Share yours and let everyone celebrate with you.',
              action: 'Share your story',
              onAction: onShare,
            ),
          ],
        ),
        AsyncValue(:final value?) => ListView.separated(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.lg, Gap.page, Gap.xxl),
          itemCount: value.items.length + 1,
          separatorBuilder: (_, _) => const SizedBox(height: Gap.lg),
          itemBuilder: (_, i) => i == value.items.length
              ? LoadMoreFooter(
                  list: value,
                  onLoadMore: () => ref.read(spotlightListProvider.notifier).loadMore(),
                )
              : SpotlightCard(
                  spotlight: value.items[i],
                  onTap: () => context.push(Routes.spotlight(value.items[i].id)),
                ),
        ),
        AsyncValue(:final error?) => ListView(
          children: [ErrorState(error: error, title: "Stories couldn't load", onRetry: refresh)],
        ),
        _ => const _ListSkeleton(),
      },
    );
  }
}

class _YoursTab extends ConsumerWidget {
  const _YoursTab({required this.onShare});

  final VoidCallback onShare;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = ref.watch(mySpotlightsProvider);
    Future<void> refresh() async {
      ref.invalidate(mySpotlightsProvider);
      await ref.read(mySpotlightsProvider.future);
    }

    return RefreshIndicator.adaptive(
      onRefresh: refresh,
      child: switch (mine) {
        AsyncValue(:final value?) when value.isEmpty => ListView(
          children: [
            EmptyState(
              icon: Icons.edit_note,
              title: 'Your stories appear here',
              message:
                  'Send in your story and follow it here while it is reviewed. '
                  'Once published, the whole community can read it.',
              action: 'Share your story',
              onAction: onShare,
            ),
          ],
        ),
        AsyncValue(:final value?) => ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: Gap.sm),
          itemCount: value.length,
          separatorBuilder: (_, _) => const Divider(height: 1, indent: Gap.page),
          itemBuilder: (_, i) => _SubmissionTile(
            spotlight: value[i],
            onTap: () => context.push(Routes.spotlight(value[i].id)),
          ),
        ),
        AsyncValue(:final error?) => ListView(
          children: [
            ErrorState(error: error, title: "Your stories couldn't load", onRetry: refresh),
          ],
        ),
        _ => const _ListSkeleton(),
      },
    );
  }
}

/// What the member sent in, and where it stands.
class _SubmissionTile extends StatelessWidget {
  const _SubmissionTile({required this.spotlight, required this.onTap});

  final Spotlight spotlight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (label, tone, note) = spotlightStatus(spotlight);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: Gap.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Tag(label, tone: tone),
                const Spacer(),
                Text('Sent ${Format.date(spotlight.createdAt)}', style: theme.textTheme.labelSmall),
              ],
            ),
            const SizedBox(height: Gap.sm),
            Text(spotlight.title, style: theme.textTheme.titleSmall),
            const SizedBox(height: 2),
            Text(note, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// Where a member's story stands, in their words.
(String, TagTone, String) spotlightStatus(Spotlight s) {
  if (s.isPublished) {
    return ('Published', TagTone.success, 'Everyone in the community can read it.');
  }
  if (s.isDeclined) {
    return (
      'Not published',
      TagTone.danger,
      'The team chose not to publish this one. Only you can see it.',
    );
  }
  return (
    'Under review',
    TagTone.warning,
    'The team reads every story before it is published. Only you can see it for now.',
  );
}

class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton();

  @override
  Widget build(BuildContext context) => SkeletonScope(
    label: 'Loading stories',
    child: ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.lg, Gap.page, Gap.lg),
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (var i = 0; i < 2; i++) ...[
          const AspectRatio(
            aspectRatio: 16 / 9,
            child: Skeleton(height: double.infinity),
          ),
          const SizedBox(height: Gap.md),
          const Row(
            children: [
              ClipOval(child: Skeleton(width: 40, height: 40)),
              SizedBox(width: Gap.md),
              Skeleton(width: 140),
            ],
          ),
          const SizedBox(height: Gap.md),
          const Skeleton(width: 240, height: 18),
          const SizedBox(height: Gap.sm),
          const Skeleton(),
          const SizedBox(height: Gap.xs),
          const Skeleton(width: 200),
          const SizedBox(height: Gap.xl),
        ],
      ],
    ),
  );
}

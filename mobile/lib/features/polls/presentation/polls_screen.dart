import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/polls/domain/poll_models.dart';
import 'package:alumunion_app/features/polls/presentation/polls_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Elections and polls open to the member: what needs their vote, what is coming, what has finished.
class PollsScreen extends ConsumerWidget {
  const PollsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final polls = ref.watch(pollsProvider);
    final theme = Theme.of(context);
    Future<void> refresh() async {
      ref.invalidate(pollsProvider);
      await ref.read(pollsProvider.future);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Polls and elections')),
      body: RefreshIndicator.adaptive(
        onRefresh: refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.lock_outline, size: 18, color: AppColors.mutedForeground),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Text(
                    'Your vote is secret. Nobody, including the administrators, can see who voted for whom.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Gap.lg),
            ...switch (polls) {
              AsyncValue(:final value?) when value.isEmpty => [
                const EmptyState(
                  scene: Scene.polls,
                  steps: [
                    'Your institution opens a vote and tells you',
                    'Read the choices and pick yours',
                    'Results show here when they are released',
                  ],
                  title: 'Nothing to vote on right now',
                  message: 'When your institution opens an election or a poll for you, it shows here and you are told.',
                ),
              ],
              AsyncValue(:final value?) => _sections(value),
              AsyncValue(:final error?) => [
                ErrorState(error: error, onRetry: refresh, title: "Polls couldn't load"),
              ],
              _ => [const LoadingState(Loading.polls, count: 3)],
            },
          ],
        ),
      ),
    );
  }

  List<Widget> _sections(List<PollSummary> polls) {
    final groups = <(String, List<PollSummary>)>[
      ('Your vote is needed', polls.where((p) => p.needsVote).toList()),
      ('Open for voting', polls.where((p) => p.isOpen && p.hasVoted).toList()),
      ('Opens soon', polls.where((p) => p.state == PollState.scheduled).toList()),
      ('Finished', polls.where((p) => p.state == PollState.closed).toList()),
    ];
    return [
      for (final (title, items) in groups)
        if (items.isNotEmpty) ...[
          SectionHeader(title),
          for (final p in items) ...[_PollTile(poll: p), const SizedBox(height: Gap.md)],
          const SizedBox(height: Gap.md),
        ],
    ];
  }
}

class _PollTile extends StatelessWidget {
  const _PollTile({required this.poll});

  final PollSummary poll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = poll;
    final when = switch (p.state) {
      PollState.scheduled => 'Opens ${Format.dateTime(p.opensAt)}',
      PollState.closed => 'Closed ${Format.date(p.closesAt)}',
      _ => switch (Format.left(p.closesAt)) {
        final left? => 'Closes in $left',
        null => 'Closing now',
      },
    };
    final (String? tag, TagTone tone) = switch (p) {
      PollSummary(needsVote: true) => ('Vote now', TagTone.success),
      PollSummary(isOpen: true, hasVoted: true) => ('You voted', TagTone.neutral),
      PollSummary(state: PollState.closed, resultsVisible: true) => (
        'Results are in',
        TagTone.success,
      ),
      PollSummary(state: PollState.scheduled) => ('Opens soon', TagTone.warning),
      _ => (null, TagTone.neutral),
    };
    final positions = '${p.positionCount} ${p.positionCount == 1 ? 'question' : 'positions'}';
    return Panel(
      onTap: () => context.push(Routes.poll(p.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(p.title, style: theme.textTheme.titleMedium)),
              if (tag != null) ...[const SizedBox(width: Gap.sm), Tag(tag, tone: tone)],
            ],
          ),
          if ((p.description ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: Gap.xs),
            Text(
              p.description!.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
          ],
          const SizedBox(height: Gap.sm),
          Text('$when · ${p.audience} · $positions', style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

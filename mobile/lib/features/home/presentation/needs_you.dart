import 'dart:math' as math;

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/features/introductions/presentation/introductions_providers.dart';
import 'package:alumunion_app/features/polls/domain/poll_models.dart';
import 'package:alumunion_app/features/polls/presentation/polls_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// What is waiting on the member: people who asked to connect, and votes not yet cast. With
/// nothing waiting, or if it can't load, Home says nothing.
class NeedsYou extends ConsumerWidget {
  const NeedsYou({required this.settings, super.key});

  final CommunitySettings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asking = settings.has(Feature.introductions)
        ? ref.watch(introSummaryProvider).value?.incomingRequests ?? 0
        : 0;
    // The one closing soonest is named.
    final votes =
        settings.has(Feature.polls)
              ? <PollSummary>[...?ref.watch(pollsProvider).value?.where((p) => p.needsVote)]
              : <PollSummary>[]
          ..sort((a, b) => a.closesAt.compareTo(b.closesAt));
    if (asking == 0 && votes.isEmpty) return const SizedBox.shrink();

    final soonest = votes.firstOrNull;
    final left = soonest == null ? null : Format.left(soonest.closesAt);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Gap.md,
        children: [
          if (soonest != null)
            _Waiting(
              icon: Icons.how_to_vote_rounded,
              title: votes.length == 1 ? 'Your vote is needed' : '${votes.length} votes need you',
              detail: [soonest.title, if (left != null) 'Closes in $left'].join('\n'),
              onTap: () => context.push(votes.length == 1 ? Routes.poll(soonest.id) : Routes.polls),
            ),
          if (asking > 0)
            _Waiting(
              icon: Icons.person_add_alt_1_rounded,
              title: asking == 1 ? '1 person wants to connect' : '$asking people want to connect',
              detail: 'See who, then accept or decline.',
              onTap: () => context.go(Routes.connectionsRequests),
            ),
        ],
      ),
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final size = math.min(48, MediaQuery.textScalerOf(context).scale(48)).toDouble();
    return Panel(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: Color.alphaBlend(primary.withValues(alpha: 0.10), AppColors.surface),
              borderRadius: BorderRadius.circular(Corner.control),
            ),
            child: Icon(icon, color: primary),
          ),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall?.copyWith(fontSize: 16)),
                const SizedBox(height: 2),
                Text(detail, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: Gap.sm),
          const Icon(Icons.chevron_right_rounded, color: AppColors.mutedForeground),
        ],
      ),
    );
  }
}

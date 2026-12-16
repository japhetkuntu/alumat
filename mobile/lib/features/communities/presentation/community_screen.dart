import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/html_body.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/communities/domain/community_models.dart';
import 'package:alumunion_app/features/communities/presentation/communities_providers.dart';
import 'package:alumunion_app/features/communities/presentation/communities_screen.dart';
import 'package:alumunion_app/features/communities/presentation/leader_tools.dart';
import 'package:alumunion_app/features/events/presentation/event_tile.dart';
import 'package:alumunion_app/features/events/presentation/events_providers.dart';
import 'package:alumunion_app/features/forum/domain/forum_models.dart';
import 'package:alumunion_app/features/forum/presentation/forum_providers.dart';
import 'package:alumunion_app/features/forum/presentation/thread_tile.dart';
import 'package:alumunion_app/features/news/presentation/news_providers.dart';
import 'package:alumunion_app/features/news/presentation/news_tile.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class CommunityScreen extends ConsumerWidget {
  const CommunityScreen({required this.communityId, super.key});

  final String communityId;

  Future<void> _leave(BuildContext context, WidgetRef ref, Community c) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave this group?'),
        content: Text(
          "You'll stop seeing ${c.name}'s events and discussions. You can ask to join again later.",
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.destructive),
            child: const Text('Leave group'),
          ),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(communityActionsProvider).leave(c.id);
      say(messenger, 'You left the group.');
    } on Object catch (e, stack) {
      say(messenger, ApiException.messageFor(e, stack));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final community = ref.watch(communityProvider(communityId));
    final loaded = community.value;
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (loaded != null && loaded.isMember && !loaded.isLeader)
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: const Icon(Icons.more_horiz),
              onSelected: (_) => _leave(context, ref, loaded),
              itemBuilder: (_) => const [PopupMenuItem(value: 'leave', child: Text('Leave group'))],
            ),
        ],
      ),
      body: switch (community) {
        AsyncValue(:final value?) => RefreshIndicator.adaptive(
          onRefresh: () async {
            ref
              ..invalidate(communityProvider(communityId))
              ..invalidate(communityMembersProvider(communityId))
              ..invalidate(communityEventsProvider(communityId))
              ..invalidate(groupNewsProvider(communityId))
              ..invalidate(communityJoinRequestsProvider(communityId))
              ..invalidate(threadListProvider(ThreadQuery(communityId: communityId)));
            await ref.read(communityProvider(communityId).future);
          },
          child: _CommunityView(community: value),
        ),
        AsyncValue(:final error?) => ErrorState(
          error: error,
          title: error is ApiException && error.statusCode == 404
              ? 'This group is no longer here'
              : "This group couldn't load",
          onRetry: () => ref.invalidate(communityProvider(communityId)),
        ),
        _ => const _CommunitySkeleton(),
      },
    );
  }
}

class _CommunityView extends ConsumerWidget {
  const _CommunityView({required this.community});

  final Community community;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final c = community;
    final description = c.description?.trim() ?? '';
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
      children: [
        if ((c.coverImageUrl ?? '').isNotEmpty) ...[
          AspectRatio(
            aspectRatio: 16 / 9,
            child: CachedNetworkImage(
              imageUrl: c.coverImageUrl!,
              fit: BoxFit.cover,
              placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
              errorWidget: (_, _, _) => const ColoredBox(color: AppColors.muted),
            ),
          ),
          const SizedBox(height: Gap.lg),
        ],
        if ((c.kind ?? '').isNotEmpty) ...[
          Text(c.kind!.toUpperCase(), style: theme.textTheme.labelSmall),
          const SizedBox(height: Gap.xs),
        ],
        Text(c.name, style: theme.textTheme.headlineSmall),
        const SizedBox(height: Gap.xs),
        Wrap(
          spacing: Gap.sm,
          runSpacing: Gap.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(c.membersLabel, style: theme.textTheme.bodySmall),
            if (c.isLeader)
              const Tag('You lead this', tone: TagTone.brand)
            else if (c.isMember)
              const Tag('Member', tone: TagTone.success),
          ],
        ),
        const SizedBox(height: Gap.lg),
        _JoinPanel(community: c),
        if (description.isNotEmpty) ...[const SizedBox(height: Gap.lg), HtmlBody(description)],
        if (c.isMember) ...[
          if (c.isLeader) ...[_JoinRequests(communityId: c.id), LeaderTools(community: c)],
          const SizedBox(height: Gap.xl),
          _Events(communityId: c.id),
          _News(communityId: c.id),
          const SizedBox(height: Gap.xl),
          _Discussion(communityId: c.id),
          const SizedBox(height: Gap.xl),
          _Members(community: c),
        ],
      ],
    );
  }
}

/// Join, the request that is waiting, or nothing for members.
class _JoinPanel extends ConsumerStatefulWidget {
  const _JoinPanel({required this.community});

  final Community community;

  @override
  ConsumerState<_JoinPanel> createState() => _JoinPanelState();
}

class _JoinPanelState extends ConsumerState<_JoinPanel> {
  bool _busy = false;

  Future<void> _run(Future<void> Function(ScaffoldMessengerState) action) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action(messenger);
    } on Object catch (e, stack) {
      say(messenger, ApiException.messageFor(e, stack));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.community;
    final actions = ref.read(communityActionsProvider);
    if (c.isMember) return const SizedBox.shrink();
    final theme = Theme.of(context);
    if (c.isPending) {
      return Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Your request is waiting', style: theme.textTheme.titleSmall),
            const SizedBox(height: 2),
            Text(
              "A group leader will review it. You'll get a notification when they decide.",
              style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
            ),
            const SizedBox(height: Gap.sm),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => _run((messenger) async {
                      await actions.leave(c.id);
                      say(messenger, 'Request cancelled.');
                    }),
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              child: const Text('Cancel request'),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          onPressed: _busy
              ? null
              : () =>
                    _run((messenger) async => showJoinOutcome(messenger, await actions.join(c.id))),
          child: _busy
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Join group'),
        ),
        const SizedBox(height: Gap.sm),
        Text(
          "Join to see this group's events, discussions and members.",
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _JoinRequests extends ConsumerWidget {
  const _JoinRequests({required this.communityId});

  final String communityId;

  Future<void> _decide(
    BuildContext context,
    WidgetRef ref,
    JoinRequest r, {
    required bool approve,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(communityActionsProvider)
          .decide(communityId, r.membershipId, approve: approve);
      say(messenger, approve ? '${r.memberName} is in.' : 'Request declined.');
    } on Object catch (e, stack) {
      say(messenger, ApiException.messageFor(e, stack));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(communityJoinRequestsProvider(communityId)).value ?? const [];
    if (requests.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            'Asking to join',
            subtitle: requests.length == 1 ? '1 request' : '${requests.length} requests',
          ),
          PanelList(
            children: [
              for (final r in requests)
                Padding(
                  padding: const EdgeInsets.all(Gap.md),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PersonAvatar(name: r.memberName, photoUrl: r.profilePictureUrl, size: 36),
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(r.memberName, style: theme.textTheme.labelLarge),
                            Text(
                              'Asked ${Format.ago(r.requestedAt)}',
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: Gap.sm),
                            Wrap(
                              spacing: Gap.sm,
                              runSpacing: Gap.sm,
                              children: [
                                FilledButton(
                                  onPressed: () => _decide(context, ref, r, approve: true),
                                  style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                                  child: const Text('Approve'),
                                ),
                                OutlinedButton(
                                  onPressed: () => _decide(context, ref, r, approve: false),
                                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                                  child: const Text('Decline'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Events extends ConsumerWidget {
  const _Events({required this.communityId});

  final String communityId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(communityEventsProvider(communityId));
    final rsvps = ref.watch(myRsvpsProvider).value ?? const {};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Upcoming events'),
        switch (events) {
          AsyncValue(:final value?) when value.isEmpty => const EmptyNote(
            icon: Icons.event_rounded,
            text: 'No upcoming events.',
          ),
          AsyncValue(:final value?) => PanelList(
            children: [
              for (final e in value)
                EventTile(
                  event: e,
                  going: rsvps.containsKey(e.id),
                  onTap: () => context.push(Routes.event(e.id)),
                ),
            ],
          ),
          AsyncValue(:final error?) => _Quiet(ApiException.messageFor(error)),
          _ => const SkeletonScope(child: PanelList(children: [SkeletonRow()])),
        },
      ],
    );
  }
}

/// The group's latest posts. The section is left out until there is one to show.
class _News extends ConsumerWidget {
  const _News({required this.communityId});

  final String communityId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final posts = ref.watch(groupNewsProvider(communityId)).value ?? const [];
    if (posts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader('News'),
          PanelList(
            children: [
              for (final p in posts)
                NewsTile(post: p, onTap: () => context.push(Routes.newsPost(p.id))),
            ],
          ),
        ],
      ),
    );
  }
}

class _Discussion extends ConsumerWidget {
  const _Discussion({required this.communityId});

  final String communityId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final threads = ref.watch(threadListProvider(ThreadQuery(communityId: communityId)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          'Discussion',
          action: 'Start one',
          onAction: () => context.push(Routes.forumNewIn(communityId)),
        ),
        switch (threads) {
          AsyncValue(:final value?) when value.items.isEmpty => const EmptyNote(
            icon: Icons.forum_rounded,
            text: 'No discussions yet. Start one: only members of this group see it.',
          ),
          AsyncValue(:final value?) => PanelList(
            children: [
              for (final t in value.items.take(5))
                ThreadTile(
                  thread: t,
                  showCommunity: false,
                  onTap: () => context.push(Routes.forumThread(t.id)),
                ),
            ],
          ),
          AsyncValue(:final error?) => _Quiet(ApiException.messageFor(error)),
          _ => const SkeletonScope(child: PanelList(children: [SkeletonRow()])),
        },
      ],
    );
  }
}

class _Members extends ConsumerWidget {
  const _Members({required this.community});

  final Community community;

  Future<void> _remove(BuildContext context, WidgetRef ref, CommunityMember m) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${m.name}?'),
        content: Text(
          "${m.name} will no longer see ${community.name}'s events and discussions. They can ask to join again.",
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.destructive),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(communityActionsProvider).remove(community.id, m.memberId);
      say(messenger, '${m.name} was removed.');
    } on Object catch (e, stack) {
      say(messenger, ApiException.messageFor(e, stack));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(communityMembersProvider(community.id));
    final me = ref.watch(sessionControllerProvider).value?.current?.member.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader('Members', subtitle: community.membersLabel),
        switch (members) {
          AsyncValue(:final value?) when value.isEmpty => const EmptyNote(
            icon: Icons.groups_rounded,
            text: 'No members yet.',
          ),
          AsyncValue(:final value?) => PanelList(
            children: [
              for (final m in [
                ...value,
              ]..sort((a, b) => (a.isLeader ? 0 : 1).compareTo(b.isLeader ? 0 : 1)))
                ListTile(
                  leading: PersonAvatar(name: m.name, photoUrl: m.profilePictureUrl, size: 36),
                  title: Text(m.name),
                  subtitle: m.isLeader ? const Text('Leader') : null,
                  trailing: community.isLeader && !m.isLeader && m.memberId != me
                      ? PopupMenuButton<String>(
                          tooltip: 'More about ${m.name}',
                          icon: const Icon(Icons.more_horiz, color: AppColors.mutedForeground),
                          onSelected: (_) => _remove(context, ref, m),
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'remove', child: Text('Remove from group')),
                          ],
                        )
                      : null,
                ),
            ],
          ),
          AsyncValue(:final error?) => _Quiet(ApiException.messageFor(error)),
          _ => const SkeletonScope(child: PanelList(children: [SkeletonRow(), SkeletonRow()])),
        },
      ],
    );
  }
}

class _Quiet extends StatelessWidget {
  const _Quiet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
  );
}

class _CommunitySkeleton extends StatelessWidget {
  const _CommunitySkeleton();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(Gap.page),
    child: SkeletonScope(
      label: 'Loading group',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Skeleton(width: 90, height: 12),
          SizedBox(height: Gap.sm),
          Skeleton(width: 260, height: 26),
          SizedBox(height: Gap.sm),
          Skeleton(width: 100),
          SizedBox(height: Gap.xl),
          Skeleton(height: 48),
          SizedBox(height: Gap.xl),
          Skeleton(),
          SizedBox(height: Gap.sm),
          Skeleton(width: 240),
        ],
      ),
    ),
  );
}

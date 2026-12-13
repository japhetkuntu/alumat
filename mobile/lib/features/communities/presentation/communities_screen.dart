import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/communities/domain/community_models.dart';
import 'package:alumunion_app/features/communities/presentation/communities_providers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Shows a short message in place of any still up, so quick actions don't queue behind each other.
void say(ScaffoldMessengerState messenger, String text) => messenger
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

/// Says how joining went: some groups let people straight in, others wait for a leader.
void showJoinOutcome(ScaffoldMessengerState messenger, Community after) =>
    say(messenger, after.isMember ? "You're in." : 'Request sent. A group leader will review it.');

class CommunitiesScreen extends ConsumerStatefulWidget {
  const CommunitiesScreen({super.key});

  @override
  ConsumerState<CommunitiesScreen> createState() => _CommunitiesScreenState();
}

class _CommunitiesScreenState extends ConsumerState<CommunitiesScreen> {
  final _search = TextEditingController();
  String? _kind;
  String? _joining;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(communityListProvider);
    await ref.read(communityListProvider.future);
  }

  Future<void> _join(Community c) async {
    setState(() => _joining = c.id);
    final messenger = ScaffoldMessenger.of(context);
    try {
      showJoinOutcome(messenger, await ref.read(communityActionsProvider).join(c.id));
    } on Object catch (e, stack) {
      say(messenger, ApiException.messageFor(e, stack));
    } finally {
      if (mounted) setState(() => _joining = null);
    }
  }

  /// Leaders first, then members, then requests still waiting.
  static int _rank(Community c) => c.isLeader ? 0 : (c.isMember ? 1 : 2);

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(communityListProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Groups')),
      body: RefreshIndicator.adaptive(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.xxl),
          children: [
            Text(
              'Find your people within the community. Ask to join the ones that are yours.',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.mutedForeground),
            ),
            const SizedBox(height: Gap.md),
            switch (list) {
              AsyncValue(:final value?) when value.isEmpty => const EmptyState(
                icon: Icons.groups_outlined,
                title: 'Groups are smaller circles inside your community',
                message: 'A group can be a chapter, a committee or a team, each with its own events and discussions. None have been created yet.',
              ),
              AsyncValue(:final value?) => _Groups(
                all: value,
                search: _search,
                kind: _kind,
                joining: _joining,
                onKind: (k) => setState(() => _kind = k),
                onSearch: () => setState(() {}),
                onOpen: (c) => context.push(Routes.community(c.id)),
                onJoin: _join,
              ),
              AsyncValue(:final error?) => ErrorState(
                error: error,
                onRetry: _refresh,
                title: "Groups couldn't load",
              ),
              _ => const SkeletonScope(
                label: 'Loading groups',
                child: PanelList(
                  children: [
                    SkeletonRow(leadingSize: 0),
                    SkeletonRow(leadingSize: 0),
                    SkeletonRow(leadingSize: 0),
                  ],
                ),
              ),
            },
          ],
        ),
      ),
    );
  }
}

class _Groups extends StatelessWidget {
  const _Groups({
    required this.all,
    required this.search,
    required this.kind,
    required this.joining,
    required this.onKind,
    required this.onSearch,
    required this.onOpen,
    required this.onJoin,
  });

  final List<Community> all;
  final TextEditingController search;
  final String? kind;
  final String? joining;
  final ValueChanged<String?> onKind;
  final VoidCallback onSearch;
  final ValueChanged<Community> onOpen;
  final ValueChanged<Community> onJoin;

  @override
  Widget build(BuildContext context) {
    final kinds = {
      for (final c in all)
        if ((c.kind ?? '').isNotEmpty) c.kind!,
    }.toList()..sort();
    final q = search.text.trim().toLowerCase();
    final shown = all
        .where((c) => kind == null || c.kind == kind)
        .where(
          (c) => q.isEmpty || '${c.name} ${c.kind ?? ''} ${c.excerpt}'.toLowerCase().contains(q),
        )
        .toList();
    final mine = shown.where((c) => c.isMember || c.isPending).toList()
      ..sort(
        (a, b) => _CommunitiesScreenState._rank(a).compareTo(_CommunitiesScreenState._rank(b)),
      );
    final others = shown.where((c) => !c.isMember && !c.isPending).toList();

    Widget section(List<Community> groups) => PanelList(
      children: [
        for (final c in groups)
          _GroupTile(
            community: c,
            joining: joining == c.id,
            onTap: () => onOpen(c),
            onJoin: () => onJoin(c),
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (all.length > 5) ...[
          TextField(
            controller: search,
            onChanged: (_) => onSearch(),
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              hintText: 'Search groups',
              prefixIcon: Icon(Icons.search, color: AppColors.mutedForeground),
            ),
          ),
          const SizedBox(height: Gap.md),
        ],
        if (kinds.length > 1) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: [
                for (final k in [null, ...kinds])
                  Padding(
                    padding: const EdgeInsets.only(right: Gap.sm),
                    child: ChoiceChip(
                      label: Text(k ?? 'All'),
                      selected: kind == k,
                      showCheckmark: false,
                      selectedColor: AppColors.foreground,
                      labelStyle: TextStyle(
                        color: kind == k ? Colors.white : AppColors.foreground,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) => onKind(k),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Gap.md),
        ],
        if (shown.isEmpty)
          const EmptyState(
            icon: Icons.search,
            title: 'No group matches that',
            message: 'Try another word.',
          ),
        if (mine.isNotEmpty) ...[
          const SectionHeader('Your groups'),
          section(mine),
          const SizedBox(height: Gap.xl),
        ],
        if (others.isNotEmpty) ...[
          SectionHeader(mine.isEmpty ? 'All groups' : 'More groups to join'),
          section(others),
        ],
      ],
    );
  }
}

class _GroupTile extends StatelessWidget {
  const _GroupTile({
    required this.community,
    required this.joining,
    required this.onTap,
    required this.onJoin,
  });

  final Community community;
  final bool joining;
  final VoidCallback onTap;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = community;
    final trailing = c.isLeader
        ? const Tag('You lead this', tone: TagTone.brand)
        : c.isMember
        ? const Tag('Member', tone: TagTone.success)
        : c.isPending
        ? const Tag('Request sent', tone: TagTone.warning)
        : OutlinedButton(
            onPressed: joining ? null : onJoin,
            style: OutlinedButton.styleFrom(minimumSize: const Size(72, 40)),
            child: joining
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Join'),
          );
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Cover(url: c.coverImageUrl, name: c.name),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if ((c.kind ?? '').isNotEmpty) ...[
                    Text(c.kind!.toUpperCase(), style: theme.textTheme.labelSmall),
                    const SizedBox(height: 2),
                  ],
                  Text(c.name, style: theme.textTheme.titleSmall),
                  if (c.excerpt.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      c.excerpt,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
                    ),
                  ],
                  const SizedBox(height: Gap.xs),
                  Text(c.membersLabel, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: Gap.md),
            trailing,
          ],
        ),
      ),
    );
  }
}

/// A group's cover as a small square, or its initial on a plain tile when it has none.
class _Cover extends StatelessWidget {
  const _Cover({required this.url, required this.name});

  final String? url;
  final String name;

  static const _size = 56.0;

  @override
  Widget build(BuildContext context) {
    final initial = Container(
      width: _size,
      height: _size,
      color: AppColors.muted,
      alignment: Alignment.center,
      child: Text(
        name.trim().isEmpty ? '' : name.trim()[0].toUpperCase(),
        style: Theme.of(context).textTheme.titleMedium?.copyWith(color: AppColors.mutedForeground),
      ),
    );
    if ((url ?? '').isEmpty) return initial;
    return SizedBox.square(
      dimension: _size,
      child: CachedNetworkImage(
        imageUrl: url!,
        fit: BoxFit.cover,
        placeholder: (_, _) => const ColoredBox(color: AppColors.muted),
        errorWidget: (_, _, _) => initial,
      ),
    );
  }
}

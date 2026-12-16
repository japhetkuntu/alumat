import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/celebrate.dart';
import 'package:alumunion_app/core/widgets/confirm.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/introductions/domain/introduction_models.dart';
import 'package:alumunion_app/features/introductions/presentation/introductions_providers.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_bell.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Private chats with members who accepted an introduction, and requests either way.
class ConnectionsScreen extends ConsumerStatefulWidget {
  const ConnectionsScreen({this.requests = false, super.key});

  /// Open on the Requests tab, e.g. after asking someone.
  final bool requests;

  @override
  ConsumerState<ConnectionsScreen> createState() => _ConnectionsScreenState();
}

class _ConnectionsScreenState extends ConsumerState<ConnectionsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: 2,
    vsync: this,
    initialIndex: widget.requests ? 1 : 0,
  );
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    // New messages and requests show up while the list is on screen. As a tab it stays built in
    // the background, where tickers are off, so it skips polling there.
    _poll = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && TickerMode.valuesOf(context).enabled) unawaited(_refresh());
    });
  }

  @override
  void didUpdateWidget(ConnectionsScreen old) {
    super.didUpdateWidget(old);
    // A link to the requests (e.g. after asking someone) when the tab is already open.
    if (widget.requests && !old.requests) _tabs.animateTo(1);
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref
      ..invalidate(introSummaryProvider)
      ..invalidate(introBoxListProvider);
    await ref.read(introSummaryProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(introSummaryProvider).value ?? const IntroSummary();
    Widget tab(String label, int count) => Tab(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
          if (count > 0) ...[const SizedBox(width: 6), UnreadCount(count)],
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Connections'),
        bottom: TabBar(
          controller: _tabs,
          labelStyle: Theme.of(context).textTheme.labelLarge,
          indicatorSize: TabBarIndicatorSize.tab,
          indicator: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(Corner.control),
          ),
          indicatorPadding: const EdgeInsets.symmetric(horizontal: Gap.xs, vertical: 4),
          dividerColor: Colors.transparent,
          splashBorderRadius: BorderRadius.circular(Corner.control),
          labelColor: AppColors.foreground,
          unselectedLabelColor: AppColors.mutedForeground,
          padding: const EdgeInsets.symmetric(horizontal: Gap.page - Gap.xs),
          labelPadding: const EdgeInsets.symmetric(horizontal: Gap.sm),
          tabs: [tab('Chats', summary.unreadChats), tab('Requests', summary.incomingRequests)],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _ChatsTab(onRefresh: _refresh, archivedCount: summary.archivedChats),
          _RequestsTab(onRefresh: _refresh),
        ],
      ),
    );
  }
}

class _ChatsTab extends ConsumerStatefulWidget {
  const _ChatsTab({required this.onRefresh, required this.archivedCount});

  final Future<void> Function() onRefresh;
  final int archivedCount;

  @override
  ConsumerState<_ChatsTab> createState() => _ChatsTabState();
}

class _ChatsTabState extends ConsumerState<_ChatsTab> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';
  bool _showArchived = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 300),
      () => setState(() => _query = text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chats = ref.watch(introBoxListProvider(IntroBox.chats, search: _query));
    final theme = Theme.of(context);
    final loaded = chats.value;
    final searchable =
        _query.isNotEmpty || (loaded != null && (loaded.items.length >= 8 || loaded.hasMore));
    return RefreshIndicator.adaptive(
      onRefresh: widget.onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.md, Gap.page, Gap.xxl),
        children: [
          // Only until they have a chat: after that the list explains itself.
          if (loaded != null && loaded.items.isEmpty && _query.isEmpty) ...[
            Text(
              'Ask a member for an introduction. If they accept, you can chat privately.',
              style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
            ),
            const SizedBox(height: Gap.md),
          ],
          if (searchable) ...[
            TextField(
              controller: _search,
              onChanged: _onSearch,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'Search your connections',
                prefixIcon: Icon(Icons.search, color: AppColors.mutedForeground),
              ),
            ),
            const SizedBox(height: Gap.md),
          ],
          switch (chats) {
            AsyncValue(:final value?)
                when value.items.isEmpty && _query.isEmpty && widget.archivedCount == 0 =>
              EmptyState(
                scene: Scene.conversations,
                steps: const [
                  'Find someone in the directory',
                  'Ask to connect and say who you are',
                  'When they accept, your chat opens here',
                ],
                title: 'No conversations yet',
                message: 'Private chats with other members live here.',
                action: 'Open the directory',
                onAction: () => context.push(Routes.directory),
              ),
            AsyncValue(:final value?) when value.items.isEmpty => Padding(
              padding: const EdgeInsets.symmetric(vertical: Gap.xl),
              child: Text(
                _query.isNotEmpty ? 'No one called “$_query”.' : 'No open conversations right now.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
              ),
            ),
            AsyncValue(:final value?) => _Paged(
              list: value,
              onMore: () => ref
                  .read(introBoxListProvider(IntroBox.chats, search: _query).notifier)
                  .loadMore(),
              row: (c) => _ChatRow(item: c),
            ),
            AsyncValue(:final error?) => ErrorState(
              error: error,
              onRetry: widget.onRefresh,
              title: "Your conversations couldn't load",
            ),
            _ => const _ListSkeleton(),
          },
          if (widget.archivedCount > 0 && _query.isEmpty) ...[
            const SizedBox(height: Gap.lg),
            InkWell(
              onTap: () => setState(() => _showArchived = !_showArchived),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Gap.md),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Ended and blocked · ${widget.archivedCount}',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: AppColors.mutedForeground,
                        ),
                      ),
                    ),
                    Icon(
                      _showArchived ? Icons.expand_less : Icons.expand_more,
                      color: AppColors.mutedForeground,
                    ),
                  ],
                ),
              ),
            ),
            if (_showArchived) const _Archived(),
          ],
        ],
      ),
    );
  }
}

class _Archived extends ConsumerWidget {
  const _Archived();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final archived = ref.watch(introBoxListProvider(IntroBox.archived));
    return switch (archived) {
      AsyncValue(:final value?) => _Paged(
        list: value,
        onMore: () => ref.read(introBoxListProvider(IntroBox.archived).notifier).loadMore(),
        row: (c) => _ChatRow(item: c, archived: true),
      ),
      AsyncValue(:final error?) => Text(ApiException.messageFor(error)),
      _ => const _ListSkeleton(rows: 2, kind: Loading.requests),
    };
  }
}

class _RequestsTab extends ConsumerWidget {
  const _RequestsTab({required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final incoming = ref.watch(introBoxListProvider(IntroBox.incoming));
    final sent = ref.watch(introBoxListProvider(IntroBox.sent));
    Widget section(
      AsyncValue<IntroList> list,
      IntroBox box,
      Widget empty,
      Widget Function(IntroItem) card,
    ) => switch (list) {
      AsyncValue(:final value?) when value.items.isEmpty => empty,
      AsyncValue(:final value?) => _Paged(
        list: value,
        separate: true,
        onMore: () => ref.read(introBoxListProvider(box).notifier).loadMore(),
        row: card,
      ),
      AsyncValue(:final error?) => _Quiet(
        icon: Icons.cloud_off_rounded,
        title: ApiException.messageFor(error),
      ),
      _ => const _ListSkeleton(rows: 2, kind: Loading.requests),
    };
    final waiting = incoming.value?.items.length ?? 0;
    return RefreshIndicator.adaptive(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.md, Gap.page, Gap.xxl),
        children: [
          _Heading('Waiting for you', count: waiting),
          section(
            incoming,
            IntroBox.incoming,
            const _Quiet(
              icon: Icons.done_all_rounded,
              title: 'Nobody is waiting on you.',
              message: 'When someone asks to connect, their note shows up here.',
            ),
            (r) => _IncomingCard(key: ValueKey(r.id), item: r),
          ),
          const SizedBox(height: Gap.xl),
          _Heading('You asked', count: sent.value?.items.length ?? 0),
          section(
            sent,
            IntroBox.sent,
            _Quiet(
              icon: Icons.waving_hand_rounded,
              title: "You haven't asked anyone yet",
              message: 'Find someone you would like to know and say why.',
              action: 'Open the directory',
              onAction: () => context.push(Routes.directory),
            ),
            (r) => _SentCard(key: ValueKey(r.id), item: r),
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.count = 0});

  final String text;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(left: Gap.xs, bottom: Gap.md),
      child: Row(
        children: [
          Flexible(child: Text(text, style: theme.textTheme.titleMedium)),
          if (count > 0) ...[
            const SizedBox(width: Gap.sm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '$count',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: primary,
                  fontWeight: FontWeight.w700,
                  fontFeatures: tabularFigures,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A section with nothing in it, said in a soft card so it doesn't read as something broken.
class _Quiet extends StatelessWidget {
  const _Quiet({required this.icon, required this.title, this.message, this.action, this.onAction});

  final IconData icon;
  final String title;
  final String? message;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: Gap.xl, vertical: Gap.xl),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(Corner.sheet),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: primary, size: 26),
          ),
          const SizedBox(height: Gap.md),
          Text(title, textAlign: TextAlign.center, style: theme.textTheme.titleSmall),
          if (message != null) ...[
            const SizedBox(height: Gap.xs),
            Text(message!, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
          ],
          if (action != null) ...[
            const SizedBox(height: Gap.md),
            FilledButton.tonal(
              onPressed: onAction,
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              child: Text(action!),
            ),
          ],
        ],
      ),
    );
  }
}

/// A panel of rows with "Show more" while the server has more.
class _Paged extends StatefulWidget {
  const _Paged({
    required this.list,
    required this.onMore,
    required this.row,
    this.separate = false,
  });

  /// Each row is its own card, rather than all of them sharing one panel.
  final bool separate;
  final IntroList list;
  final Future<void> Function() onMore;
  final Widget Function(IntroItem) row;

  @override
  State<_Paged> createState() => _PagedState();
}

class _PagedState extends State<_Paged> {
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.separate)
        for (final (n, i) in widget.list.items.indexed)
          Padding(
            padding: EdgeInsets.only(top: n == 0 ? 0 : Gap.md),
            child: widget.row(i),
          )
      else
        PanelList(children: [for (final i in widget.list.items) widget.row(i)]),
      if (widget.list.hasMore)
        Padding(
          padding: const EdgeInsets.only(top: Gap.sm),
          child: TextButton(
            onPressed: widget.list.loadingMore
                ? null
                : () async {
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      await widget.onMore();
                    } on Object catch (e, stack) {
                      messenger.showSnackBar(
                        SnackBar(content: ToastContent.error(ApiException.messageFor(e, stack))),
                      );
                    }
                  },
            child: Text(widget.list.loadingMore ? 'Loading…' : 'Show more'),
          ),
        ),
    ],
  );
}

class _ChatRow extends StatelessWidget {
  const _ChatRow({required this.item, this.archived = false});

  final IntroItem item;
  final bool archived;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = item;
    final preview = archived && c.condition == IntroCondition.ended && c.endedByMe
        ? 'You ended this. Tap to resume.'
        : c.lastMessagePreview != null
        ? '${c.lastMessageMine ? 'You: ' : ''}${c.lastMessagePreview}'
        : c.other.headline ?? 'Say hello';
    final strong = c.unread && !archived;
    return InkWell(
      onTap: () => context.push(Routes.conversation(c.id)),
      child: Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Row(
          children: [
            PersonAvatar(name: c.other.name, photoUrl: c.other.photoUrl, size: 48),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          c.other.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: strong ? FontWeight.w700 : FontWeight.w600,
                          ),
                        ),
                      ),
                      if (archived)
                        Tag(c.condition == IntroCondition.blocked ? 'Blocked' : 'Ended')
                      else if (c.lastMessageAt != null)
                        Text(
                          Format.stamp(c.lastMessageAt!),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: strong ? AppColors.foreground : null,
                            fontWeight: strong ? FontWeight.w600 : null,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: strong ? AppColors.foreground : AppColors.mutedForeground,
                            fontWeight: strong ? FontWeight.w500 : null,
                          ),
                        ),
                      ),
                      if (strong)
                        Semantics(
                          label: 'Unread',
                          child: Container(
                            width: 10,
                            height: 10,
                            margin: const EdgeInsets.only(left: Gap.sm),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Who the request is with, at the top of its card. Opens their full request.
class _Who extends ConsumerWidget {
  const _Who({required this.item, required this.line});

  final IntroItem item;
  final String? line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = item.other;
    return Row(
      children: [
        PersonAvatar(name: p.name, photoUrl: p.photoUrl, size: 52),
        const SizedBox(width: Gap.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium,
              ),
              if (line != null && line!.isNotEmpty)
                Text(
                  line!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ),
        ),
        const SizedBox(width: Gap.sm),
        Text(Format.stamp(item.createdAt), style: theme.textTheme.labelSmall),
      ],
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.id, required this.children});

  final String id;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(Corner.sheet),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => context.push(Routes.conversation(id)),
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    ),
  );
}

/// Someone asking to connect: who they are, what they wrote, and both answers right there.
class _IncomingCard extends ConsumerStatefulWidget {
  const _IncomingCard({required this.item, super.key});

  final IntroItem item;

  @override
  ConsumerState<_IncomingCard> createState() => _IncomingCardState();
}

class _IncomingCardState extends ConsumerState<_IncomingCard> {
  /// The answer on its way: true accepting, false declining.
  bool? _busy;

  Future<void> _answer({required bool accept}) async {
    final item = widget.item;
    final messenger = ScaffoldMessenger.of(context);
    final overlay = Overlay.of(context, rootOverlay: true);
    final router = GoRouter.of(context);
    final actions = ref.read(introActionsProvider);
    if (!accept &&
        !await askToConfirm(
          context,
          icon: Icons.person_remove_rounded,
          title: 'Decline this request?',
          message: "${item.other.firstName} won't be told. You can't undo this.",
          confirm: 'Decline',
          destructive: true,
        )) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = accept);
    try {
      final target = await actions.answer(item, accept: accept);
      if (accept) {
        celebrate(
          overlay,
          title: "You're connected",
          message: 'Say hello to ${item.other.firstName}',
        );
        router.push(Routes.conversation(target ?? item.id)).ignore();
      } else {
        messenger.showSnackBar(
          const SnackBar(content: ToastContent("Declined. They won't be told.")),
        );
      }
    } on Object catch (e, stack) {
      messenger.showSnackBar(
        SnackBar(content: ToastContent.error(ApiException.messageFor(e, stack))),
      );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final r = widget.item;
    final settings = ref.watch(communitySettingsProvider).orDefault;
    final year = r.other.graduationYear ?? 0;
    final reopen = r.reopensIntroductionId != null;
    final note = (r.reason ?? '').trim();
    const height = Size(0, 46);
    return _RequestCard(
      id: r.id,
      children: [
        _Who(
          item: r,
          line:
              r.other.headline ??
              (settings.hasGraduationYears && year > 0 ? settings.yearLabel(year) : null),
        ),
        if (reopen) ...[
          const SizedBox(height: Gap.md),
          Text(
            'Wants to pick your chat back up',
            style: theme.textTheme.labelMedium?.copyWith(color: primary),
          ),
        ],
        if (note.isNotEmpty) ...[
          const SizedBox(height: Gap.md),
          // Their words, as the first message of the chat this could become.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: Gap.md),
            decoration: const BoxDecoration(
              color: AppColors.muted,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(6),
                topRight: Radius.circular(20),
                bottomLeft: Radius.circular(20),
                bottomRight: Radius.circular(20),
              ),
            ),
            child: Text(
              note,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
        const SizedBox(height: Gap.md),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: _busy == null ? () => _answer(accept: false) : null,
                style: FilledButton.styleFrom(
                  minimumSize: height,
                  backgroundColor: AppColors.muted,
                  foregroundColor: AppColors.foreground,
                  elevation: 0,
                ),
                child: Text(_busy == false ? 'Declining…' : 'Decline'),
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: FilledButton(
                onPressed: _busy == null ? () => _answer(accept: true) : null,
                style: FilledButton.styleFrom(minimumSize: height),
                child: Text(_busy == true ? 'Accepting…' : 'Accept'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Someone this member asked, still to answer.
class _SentCard extends ConsumerStatefulWidget {
  const _SentCard({required this.item, super.key});

  final IntroItem item;

  @override
  ConsumerState<_SentCard> createState() => _SentCardState();
}

class _SentCardState extends ConsumerState<_SentCard> {
  bool _busy = false;

  Future<void> _withdraw() async {
    final item = widget.item;
    final messenger = ScaffoldMessenger.of(context);
    final actions = ref.read(introActionsProvider);
    if (!await askToConfirm(
      context,
      icon: Icons.undo_rounded,
      title: 'Withdraw your request?',
      message: "${item.other.firstName} won't see it any more.",
      confirm: 'Withdraw',
      destructive: true,
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await actions.withdraw(item.id, item.other.id);
      messenger.showSnackBar(const SnackBar(content: ToastContent('Request withdrawn.')));
    } on Object catch (e, stack) {
      messenger.showSnackBar(
        SnackBar(content: ToastContent.error(ApiException.messageFor(e, stack))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = widget.item;
    final note = (r.reason ?? '').trim();
    return _RequestCard(
      id: r.id,
      children: [
        _Who(item: r, line: r.other.headline),
        if (note.isNotEmpty) ...[
          const SizedBox(height: Gap.md),
          Text(
            '“$note”',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
          ),
        ],
        const SizedBox(height: Gap.sm),
        Row(
          children: [
            const Icon(Icons.schedule_rounded, size: 18, color: AppColors.mutedForeground),
            const SizedBox(width: 6),
            Expanded(child: Text('No reply yet', style: theme.textTheme.bodySmall)),
            TextButton(
              onPressed: _busy ? null : _withdraw,
              child: Text(_busy ? 'Withdrawing…' : 'Withdraw'),
            ),
          ],
        ),
      ],
    );
  }
}

class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton({this.rows = 4, this.kind = Loading.chats});

  final int rows;
  final Loading kind;

  @override
  Widget build(BuildContext context) => LoadingState(kind, count: rows);
}

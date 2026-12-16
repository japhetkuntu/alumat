import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/blocks/presentation/blocks.dart';
import 'package:alumunion_app/features/forum/domain/forum_models.dart';
import 'package:alumunion_app/features/forum/presentation/forum_providers.dart';
import 'package:alumunion_app/features/reports/presentation/report_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class ThreadScreen extends ConsumerWidget {
  const ThreadScreen({required this.threadId, super.key});

  final String threadId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final thread = ref.watch(forumThreadProvider(threadId));
    final posts = ref.watch(threadPostsProvider(threadId));
    final me = ref.watch(sessionControllerProvider).value?.current?.member.id;
    Future<void> refresh() async {
      ref
        ..invalidate(forumThreadProvider(threadId))
        ..invalidate(threadPostsProvider(threadId));
      await ref.read(threadPostsProvider(threadId).future);
    }

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (thread.value case final t?)
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (choice) async {
                if (choice == 'report') {
                  return await showReportSheet(
                    context,
                    heading: 'Report this thread',
                    target: (type: 'ForumThread', id: t.id, title: t.title),
                  );
                }
                // Their thread goes out of sight with the block, so leave it.
                if (await confirmAndBlock(context, ref, memberId: t.authorId, name: t.author) &&
                    context.mounted) {
                  context.pop();
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'report', child: Text('Report thread')),
                if (t.authorId.isNotEmpty && t.authorId != me)
                  PopupMenuItem(value: 'block', child: Text('Block ${t.author}')),
              ],
            ),
        ],
      ),
      body: switch ((thread, posts)) {
        (AsyncValue(:final error?), _) || (_, AsyncValue(:final error?)) => ErrorState(
          error: error,
          onRetry: refresh,
          title: error is ApiException && error.statusCode == 404
              ? 'This thread is no longer here'
              : "This thread couldn't load",
        ),
        (AsyncValue(value: final t?), AsyncValue(value: final p?)) => Column(
          children: [
            Expanded(
              child: RefreshIndicator.adaptive(
                onRefresh: refresh,
                child: _Posts(thread: t, posts: p),
              ),
            ),
            if (t.isClosed) const _ClosedNotice() else _ReplyBox(thread: t),
          ],
        ),
        _ => const _ThreadSkeleton(),
      },
    );
  }
}

class _Posts extends ConsumerWidget {
  const _Posts({required this.thread, required this.posts});

  final ForumThread thread;
  final PagedList<ForumPost> posts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final me = ref.watch(sessionControllerProvider).value?.current?.member.id;
    final items = posts.items;
    final opening = items.isEmpty ? null : items.first;
    final replies = items.skip(1).toList();
    // The reply the most people found helpful, if any did, so a good answer is easy to spot.
    final topHelpful = replies.fold<ForumPost?>(
      null,
      (best, p) => p.helpfulCount > (best?.helpfulCount ?? 0) ? p : best,
    );
    final tags = [
      if (thread.categoryName != null && thread.categoryName!.isNotEmpty) Tag(thread.categoryName!),
      if (thread.communityName != null && thread.communityName!.isNotEmpty)
        Tag(thread.communityName!, tone: TagTone.brand),
      if (thread.isPinned) const Tag('Pinned', tone: TagTone.warning),
      if (thread.isClosed) const Tag('Closed'),
    ];

    Future<void> toggle(ForumPost post) async {
      try {
        await ref.read(threadPostsProvider(thread.id).notifier).toggleHelpful(post.id);
      } on Object catch (e, stack) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: ToastContent.error(ApiException.messageFor(e, stack))));
        }
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.xl),
      children: [
        if (tags.isNotEmpty) ...[
          Wrap(spacing: Gap.xs, runSpacing: Gap.xs, children: tags),
          const SizedBox(height: Gap.sm),
        ],
        Text(thread.title, style: theme.textTheme.headlineSmall),
        const SizedBox(height: Gap.xs),
        Text(
          '${Format.date(thread.createdAt)} · ${thread.repliesLabel}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: Gap.lg),
        if (opening != null) _PostCard(post: opening, isOpening: true, tinted: true),
        const SizedBox(height: Gap.lg),
        if (replies.isEmpty && !posts.hasMore)
          EmptyNote(
            icon: Icons.chat_bubble_rounded,
            text: thread.isClosed
                ? 'No replies.'
                : 'No replies yet. A line of advice, an answer or your own story is all it takes.',
          )
        else ...[
          Semantics(
            header: true,
            child: Text(thread.repliesLabel, style: theme.textTheme.labelLarge),
          ),
          const SizedBox(height: Gap.sm),
          for (final r in replies) ...[
            _PostCard(
              post: r,
              mostHelpful: topHelpful?.id == r.id,
              isMine: r.authorId == me,
              onHelpful: () => toggle(r),
              onReport: r.authorId == me
                  ? null
                  : () => showReportSheet(
                      context,
                      heading: 'Report this reply',
                      target: (type: 'ForumPost', id: r.id, title: null),
                    ),
              onBlock: r.authorId == me || r.authorId.isEmpty
                  ? null
                  : () => confirmAndBlock(context, ref, memberId: r.authorId, name: r.author),
            ),
            const SizedBox(height: Gap.sm),
          ],
          LoadMoreFooter(
            list: posts,
            onLoadMore: () => ref.read(threadPostsProvider(thread.id).notifier).loadMore(),
          ),
        ],
      ],
    );
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard({
    required this.post,
    this.isOpening = false,
    this.tinted = false,
    this.mostHelpful = false,
    this.isMine = false,
    this.onHelpful,
    this.onReport,
    this.onBlock,
  });

  final ForumPost post;
  final bool isOpening;
  final bool tinted;
  final bool mostHelpful;
  final bool isMine;
  final VoidCallback? onHelpful;
  final VoidCallback? onReport;
  final VoidCallback? onBlock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tinted ? primary.withValues(alpha: 0.05) : AppColors.surface,
        border: Border.all(color: tinted ? primary.withValues(alpha: 0.25) : AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PersonAvatar(name: post.author, photoUrl: post.authorProfilePictureUrl, size: 32),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Wrap(
                    spacing: Gap.xs,
                    runSpacing: Gap.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(post.author, style: theme.textTheme.labelLarge),
                      if (isOpening) const Tag('Started the thread'),
                      if (mostHelpful) const Tag('Most helpful', tone: TagTone.success),
                    ],
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Text(Format.ago(post.createdAt), style: theme.textTheme.labelSmall),
                if (onReport != null || onBlock != null)
                  SizedBox(
                    width: 32,
                    height: 32,
                    child: PopupMenuButton<String>(
                      tooltip: 'More about this reply',
                      padding: EdgeInsets.zero,
                      icon: const Icon(
                        Icons.more_horiz,
                        size: 20,
                        color: AppColors.mutedForeground,
                      ),
                      onSelected: (v) => (v == 'report' ? onReport : onBlock)?.call(),
                      itemBuilder: (_) => [
                        if (onReport != null)
                          const PopupMenuItem(value: 'report', child: Text('Report reply')),
                        if (onBlock != null)
                          PopupMenuItem(value: 'block', child: Text('Block ${post.author}')),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: Gap.sm),
            SelectableText(post.content, style: theme.textTheme.bodyMedium?.copyWith(height: 1.5)),
            if (!isOpening) ...[
              const SizedBox(height: Gap.sm),
              if (!isMine)
                _HelpfulButton(post: post, onPressed: onHelpful)
              else if (post.helpfulCount > 0)
                Text(
                  '${post.helpfulCount} found this helpful',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HelpfulButton extends StatelessWidget {
  const _HelpfulButton({required this.post, required this.onPressed});

  final ForumPost post;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final marked = post.markedHelpfulByMe;
    final label = marked ? 'Marked helpful' : 'Helpful';
    return Semantics(
      toggled: marked,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.check, size: 16),
        label: Text(post.helpfulCount > 0 ? '$label · ${post.helpfulCount}' : label),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 36),
          tapTargetSize: MaterialTapTargetSize.padded,
          padding: const EdgeInsets.symmetric(horizontal: Gap.md),
          foregroundColor: marked ? primary : AppColors.mutedForeground,
          backgroundColor: marked ? primary.withValues(alpha: 0.08) : null,
          side: BorderSide(color: marked ? primary : AppColors.border),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class _ReplyBox extends ConsumerStatefulWidget {
  const _ReplyBox({required this.thread});

  final ForumThread thread;

  @override
  ConsumerState<_ReplyBox> createState() => _ReplyBoxState();
}

class _ReplyBoxState extends ConsumerState<_ReplyBox> {
  final _text = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final content = _text.text.trim();
    if (content.isEmpty || _busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(threadPostsProvider(widget.thread.id).notifier).reply(content);
      _text.clear();
      if (mounted) FocusScope.of(context).unfocus();
      messenger.showSnackBar(const SnackBar(content: ToastContent('Reply posted.')));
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
    final first = widget.thread.author.split(' ').first;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.sm, Gap.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  minLines: 1,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(hintText: 'Reply to $first', isDense: true),
                ),
              ),
              const SizedBox(width: Gap.xs),
              ListenableBuilder(
                listenable: _text,
                builder: (context, _) => IconButton(
                  tooltip: 'Post reply',
                  onPressed: _text.text.trim().isEmpty || _busy ? null : _send,
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          Icons.send,
                          color: _text.text.trim().isEmpty
                              ? null
                              : Theme.of(context).colorScheme.primary,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClosedNotice extends StatelessWidget {
  const _ClosedNotice();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: AppColors.muted,
      border: Border(top: BorderSide(color: AppColors.border)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline, size: 18, color: AppColors.mutedForeground),
            const SizedBox(width: Gap.sm),
            Text(
              'This thread is closed to new replies',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    ),
  );
}

class _ThreadSkeleton extends StatelessWidget {
  const _ThreadSkeleton();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(Gap.page),
    child: SkeletonScope(
      caption: LoadingCaption(Loading.thread),
      label: 'Loading thread',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Skeleton(width: 90, height: 18),
          SizedBox(height: Gap.md),
          Skeleton(width: 300, height: 24),
          SizedBox(height: Gap.sm),
          Skeleton(width: 200, height: 24),
          SizedBox(height: Gap.xl),
          Skeleton(),
          SizedBox(height: Gap.sm),
          Skeleton(),
          SizedBox(height: Gap.sm),
          Skeleton(width: 220),
          SizedBox(height: Gap.xl),
          SkeletonRow(leadingSize: 32),
          SizedBox(height: Gap.md),
          SkeletonRow(leadingSize: 32),
        ],
      ),
    ),
  );
}

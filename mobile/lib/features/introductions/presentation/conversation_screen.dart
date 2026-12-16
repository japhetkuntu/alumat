import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/state/drafts.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/confirm.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/message_composer.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/blocks/presentation/blocks.dart';
import 'package:alumunion_app/features/introductions/domain/introduction_models.dart';
import 'package:alumunion_app/features/introductions/presentation/introduce_button.dart';
import 'package:alumunion_app/features/introductions/presentation/introductions_providers.dart';
import 'package:alumunion_app/features/reports/presentation/report_sheet.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Messages from one member to the next within this many minutes sit together without a time under each.
const _groupGap = Duration(minutes: 5);

void _say(ScaffoldMessengerState messenger, String text, {bool error = false}) => messenger
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: error ? ToastContent.error(text) : ToastContent(text)));

/// One introduction: the request while it waits, then the private chat.
class ConversationScreen extends ConsumerStatefulWidget {
  const ConversationScreen({required this.id, super.key});

  final String id;

  @override
  ConsumerState<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends ConsumerState<ConversationScreen> {
  Timer? _poll;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _startPolling();
    // No point asking for messages while the app is in the background; ask at once on coming back.
    _lifecycle = AppLifecycleListener(
      onHide: () => _poll?.cancel(),
      onShow: () {
        _check();
        _startPolling();
      },
    );
  }

  // New messages arrive while the chat is open. Polling does nothing once nothing can be sent.
  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _check());
  }

  void _check() {
    final detail = ref.read(conversationProvider(widget.id)).value;
    if (detail == null || !detail.canSend) return;
    unawaited(ref.read(conversationProvider(widget.id).notifier).poll().catchError((Object _) {}));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final conversation = ref.watch(conversationProvider(widget.id));
    return switch (conversation) {
      AsyncValue(:final value?) => _Loaded(detail: value),
      AsyncValue(:final error?) => Scaffold(
        appBar: AppBar(),
        body: ErrorState(
          error: error,
          onRetry: () => ref.invalidate(conversationProvider(widget.id)),
          title: error is ApiException && (error.statusCode == 404 || error.statusCode == 403)
              ? "This conversation isn't available"
              : "This conversation couldn't load",
        ),
      ),
      _ => Scaffold(
        appBar: AppBar(),
        body: const SkeletonScope(
          caption: LoadingCaption(Loading.chat),
          label: 'Loading the conversation',
          child: Padding(
            padding: EdgeInsets.all(Gap.page),
            child: Column(children: [SkeletonRow(leadingSize: 48), SkeletonRow(leadingSize: 48)]),
          ),
        ),
      ),
    };
  }
}

class _Loaded extends ConsumerWidget {
  const _Loaded({required this.detail});

  final IntroDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = detail.item;
    final other = item.other;
    final theme = Theme.of(context);
    final Widget body;
    if (item.waitingForMe) {
      body = _IncomingRequest(item: item);
    } else if (item.waitingForThem) {
      body = _Waiting(item: item);
    } else {
      body = _Chat(detail: detail);
    }
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            PersonAvatar(name: other.name, photoUrl: other.photoUrl, size: 36),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    other.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(
                    other.headline ?? 'Member',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [_Menu(item: item)],
      ),
      body: body,
    );
  }
}

/// Leaves a conversation that no longer exists for this member, wherever they opened it from.
void _leave(GoRouter router) => router.canPop() ? router.pop() : router.go(Routes.connections);

enum _Action { resume, end, report, block, unblock }

class _Menu extends ConsumerWidget {
  const _Menu({required this.item});

  final IntroItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final first = item.other.firstName;
    final blocked = item.condition == IntroCondition.blocked;
    final entries = <(_Action, String)>[
      if (item.condition == IntroCondition.ended && item.endedByMe)
        (_Action.resume, 'Resume conversation'),
      if (item.status == 'Accepted' && item.condition == IntroCondition.open)
        (_Action.end, 'End conversation'),
      if (item.wasConnected) (_Action.report, 'Report'),
      if (blocked) (_Action.unblock, 'Unblock $first') else (_Action.block, 'Block $first'),
    ];
    return PopupMenuButton<_Action>(
      tooltip: 'Options for your conversation with $first',
      icon: const Icon(Icons.more_vert),
      onSelected: (a) => _run(context, ref, a),
      itemBuilder: (_) => [
        for (final (action, label) in entries)
          PopupMenuItem(
            value: action,
            child: Text(
              label,
              style: action == _Action.block ? const TextStyle(color: AppColors.destructive) : null,
            ),
          ),
      ],
    );
  }

  Future<void> _run(BuildContext context, WidgetRef ref, _Action action) async {
    final actions = ref.read(introActionsProvider);
    final messenger = ScaffoldMessenger.of(context);
    final other = item.other;
    try {
      switch (action) {
        case _Action.resume:
          await actions.resume(item.id, other.id);
          _say(messenger, 'Conversation resumed.');
        case _Action.end:
          if (!await _confirm(
            context,
            icon: Icons.chat_bubble_outline_rounded,
            title: 'End this conversation?',
            message:
                'Neither of you will be able to send more messages. You can both still read what was said, '
                'and you can resume it later.',
            confirm: 'End conversation',
            destructive: true,
          )) {
            return;
          }
          await actions.end(item.id, other.id);
          _say(messenger, 'Conversation ended.');
        case _Action.report:
          if (!context.mounted) return;
          await showReportSheet(
            context,
            heading: 'Report this conversation',
            note:
                'The administrators will see your reason and the latest messages, and review them within 24 hours. ${other.firstName} isn’t told who reported it.',
            send: (reason, details) => actions.report(item.id, reason, details),
          );
        case _Action.block:
          if (!context.mounted) return;
          if (await confirmAndBlock(context, ref, memberId: other.id, name: other.name)) {
            actions.blocked(item.id, other.id);
          }
        case _Action.unblock:
          await actions.unblock(item.id, other.id);
          _say(messenger, 'Unblocked. You can message each other again.');
      }
    } on Object catch (e, stack) {
      _say(messenger, ApiException.messageFor(e, stack), error: true);
    }
  }
}

Future<bool> _confirm(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
  required String confirm,
  bool destructive = false,
}) async => await askToConfirm(
  context,
  icon: icon,
  title: title,
  message: message,
  confirm: confirm,
  destructive: destructive,
);

/// Someone asked to be introduced: who, why, and Accept or Decline.
class _IncomingRequest extends ConsumerStatefulWidget {
  const _IncomingRequest({required this.item});

  final IntroItem item;

  @override
  ConsumerState<_IncomingRequest> createState() => _IncomingRequestState();
}

class _IncomingRequestState extends ConsumerState<_IncomingRequest> {
  bool? _busy;

  Future<void> _answer({required bool accept}) async {
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final item = widget.item;
    // Accept and Decline sit together, and a decline can't be undone: check it was meant.
    if (!accept &&
        !await _confirm(
          context,
          icon: Icons.person_off_rounded,
          title: 'Decline this request?',
          message:
              "${item.other.firstName} won't be told. You can't undo this, so if you're not sure, "
              'leave it for now.',
          confirm: 'Decline',
          destructive: true,
        )) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = accept);
    try {
      final target = await ref.read(introActionsProvider).answer(item, accept: accept);
      if (!accept) {
        _say(messenger, "Declined. They won't be told.");
        _leave(router);
        return;
      }
      _say(
        messenger,
        item.reopensIntroductionId != null
            ? 'Your conversation with ${item.other.name} is back.'
            : "You're now connected with ${item.other.name}.",
      );
      if (target != null && target != item.id) {
        unawaited(router.pushReplacement(Routes.conversation(target)));
      }
    } on Object catch (e, stack) {
      _say(messenger, ApiException.messageFor(e, stack), error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = widget.item;
    final other = item.other;
    final reopen = item.reopensIntroductionId != null;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xl, Gap.page, Gap.xxl),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: PersonAvatar(name: other.name, photoUrl: other.photoUrl, size: 72),
        ),
        const SizedBox(height: Gap.lg),
        Text(
          reopen
              ? '${other.name} would like to pick your conversation back up'
              : '${other.name} would like to be introduced to you',
          style: theme.textTheme.titleLarge,
        ),
        if (other.headline != null) ...[
          const SizedBox(height: Gap.xs),
          Text(
            other.headline!,
            style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
          ),
        ],
        const SizedBox(height: Gap.xs),
        Text('Asked ${Format.ago(item.createdAt)}', style: theme.textTheme.bodySmall),
        if ((item.reason ?? '').isNotEmpty) ...[
          const SizedBox(height: Gap.lg),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${other.firstName}’s note', style: theme.textTheme.labelMedium),
                const SizedBox(height: Gap.xs),
                Text(item.reason!, style: theme.textTheme.bodyLarge),
              ],
            ),
          ),
        ],
        const SizedBox(height: Gap.xl),
        FilledButton(
          onPressed: _busy == null ? () => _answer(accept: true) : null,
          child: Text(_busy == true ? 'Accepting…' : (reopen ? 'Accept and reopen' : 'Accept')),
        ),
        const SizedBox(height: Gap.sm),
        OutlinedButton(
          onPressed: _busy == null ? () => _answer(accept: false) : null,
          child: Text(_busy == false ? 'Declining…' : 'Decline'),
        ),
        const SizedBox(height: Gap.md),
        Text(
          reopen
              ? "Accepting reopens your earlier chat with all its messages. They won't be told if you decline."
              : "Nothing is shared until you accept. They won't be told if you decline.",
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// This member asked; nothing to do but wait, or take it back.
class _Waiting extends ConsumerStatefulWidget {
  const _Waiting({required this.item});

  final IntroItem item;

  @override
  ConsumerState<_Waiting> createState() => _WaitingState();
}

class _WaitingState extends ConsumerState<_Waiting> {
  bool _busy = false;

  Future<void> _withdraw() async {
    final item = widget.item;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    if (!await _confirm(
      context,
      icon: Icons.undo_rounded,
      title: 'Withdraw your request?',
      message: "${item.other.firstName} won't see it. You can ask again later.",
      confirm: 'Withdraw',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(introActionsProvider).withdraw(item.id, item.other.id);
      _say(messenger, 'Request withdrawn.');
      _leave(router);
    } on Object catch (e, stack) {
      _say(messenger, ApiException.messageFor(e, stack), error: true);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final theme = Theme.of(context);
    final first = item.other.firstName;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xl, Gap.page, Gap.xxl),
      children: [
        Text('Waiting for $first to reply', style: theme.textTheme.titleLarge),
        const SizedBox(height: Gap.xs),
        Text('Sent ${Format.ago(item.createdAt)}', style: theme.textTheme.bodySmall),
        if ((item.reason ?? '').isNotEmpty) ...[
          const SizedBox(height: Gap.lg),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your note', style: theme.textTheme.labelMedium),
                const SizedBox(height: Gap.xs),
                Text(item.reason!, style: theme.textTheme.bodyLarge),
              ],
            ),
          ),
        ],
        const SizedBox(height: Gap.lg),
        Text(
          "You'll be able to chat as soon as they accept, and we'll let you know.",
          style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
        ),
        const SizedBox(height: Gap.xl),
        OutlinedButton(
          onPressed: _busy ? null : _withdraw,
          child: Text(_busy ? 'Withdrawing…' : 'Withdraw request'),
        ),
      ],
    );
  }
}

/// The messages, newest at the bottom, and the box to write in (or why there isn't one).
class _Chat extends ConsumerStatefulWidget {
  const _Chat({required this.detail});

  final IntroDetail detail;

  @override
  ConsumerState<_Chat> createState() => _ChatState();
}

class _ChatState extends ConsumerState<_Chat> {
  late final Map<String, String> _drafts = ref.read(draftsProvider);
  late final _text = TextEditingController(text: _drafts['chat:$_id']);
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final ValueNotifier<bool> _scrolledUp = ValueNotifier(false);
  bool _loadingOlder = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => _drafts['chat:$_id'] = _text.text);
    _scroll.addListener(() {
      _scrolledUp.value = _scroll.offset > 500;
      _maybeLoadOlder();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    _scroll.dispose();
    _scrolledUp.dispose();
    super.dispose();
  }

  String get _id => widget.detail.item.id;

  // The list is reversed, so the oldest messages are at the far end of the scroll.
  void _maybeLoadOlder() {
    if (_loadingOlder || !widget.detail.hasMoreBefore) return;
    if (_scroll.position.extentAfter > 300) return;
    unawaited(_loadOlder());
  }

  Future<void> _loadOlder() async {
    setState(() => _loadingOlder = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(conversationProvider(_id).notifier).loadOlder();
    } on Object {
      _say(messenger, "Couldn't load earlier messages.", error: true);
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  void _toLatest() {
    if (!_scroll.hasClients) return;
    _scroll
        .animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut)
        .ignore();
  }

  Future<void> _deliver(Future<void> Function(Conversation chat) how) async {
    final messenger = ScaffoldMessenger.of(context);
    unawaited(HapticFeedback.lightImpact());
    _toLatest();
    try {
      await how(ref.read(conversationProvider(_id).notifier));
    } on Object catch (e, stack) {
      // The message is still in the chat, marked as not sent, with its own buttons: a toast would only
      // cover them. One is shown when the server refused it, because then the reason matters.
      final reason = ApiException.messageFor(e, stack);
      final code = e is ApiException ? e.statusCode ?? 0 : 0;
      if (code >= 400 && code < 500) _say(messenger, reason, error: true);
    }
  }

  void _send() {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    _text.clear();
    unawaited(_deliver((chat) => chat.send(body)));
  }

  @override
  Widget build(BuildContext context) {
    final detail = widget.detail;
    final item = detail.item;
    final messages = detail.messages;
    final first = item.other.firstName;
    final own = messages.where((m) => m.mine && !m.id.startsWith('local-'));
    final lastOwn = own.isEmpty ? null : own.last.id;
    final head = <Widget>[
      if (detail.hasMoreBefore)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Gap.md),
          child: Center(
            child: _loadingOlder
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : TextButton(onPressed: _loadOlder, child: const Text('Load earlier messages')),
          ),
        ),
      _Intro(item: item, firstMessage: messages.isEmpty && detail.canSend),
      if (messages.isEmpty && detail.canSend)
        _Starters(
          first: first,
          onPick: (s) {
            _text.text = s;
            _focus.requestFocus();
          },
        ),
    ];

    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              // Reversed, so it starts at the newest, and built as it scrolls: a long history costs nothing.
              ListView.builder(
                controller: _scroll,
                reverse: true,
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(Gap.page, Gap.md, Gap.page, Gap.md),
                itemCount: messages.length + head.length,
                itemBuilder: (context, index) {
                  if (index >= messages.length) {
                    return head[head.length - 1 - (index - messages.length)];
                  }
                  final i = messages.length - 1 - index;
                  return _MessageRow(
                    key: ValueKey(messages[i].id),
                    message: messages[i],
                    previous: i > 0 ? messages[i - 1] : null,
                    next: i < messages.length - 1 ? messages[i + 1] : null,
                    seenAt: messages[i].id == lastOwn ? detail.otherReadAt : null,
                    onRetry: () => unawaited(_deliver((chat) => chat.retry(messages[i]))),
                    onDiscard: () =>
                        ref.read(conversationProvider(_id).notifier).discard(messages[i]),
                  );
                },
              ),
              Positioned(
                right: Gap.md,
                bottom: Gap.md,
                child: ValueListenableBuilder(
                  valueListenable: _scrolledUp,
                  builder: (context, up, child) => IgnorePointer(
                    ignoring: !up,
                    child: ExcludeSemantics(
                      excluding: !up,
                      child: AnimatedScale(
                        scale: up ? 1 : 0,
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOut,
                        child: child,
                      ),
                    ),
                  ),
                  child: IconButton(
                    tooltip: 'Go to the latest message',
                    onPressed: _toLatest,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.surface,
                      shape: const CircleBorder(),
                      elevation: 3,
                      shadowColor: Colors.black38,
                    ),
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (detail.canSend)
          MessageComposer(
            controller: _text,
            focusNode: _focus,
            hint: 'Message $first',
            sendTooltip: 'Send message',
            maxLength: introMessageMax,
            onSend: _send,
          )
        else
          _ClosedNotice(item: item),
      ],
    );
  }
}

bool _sameDay(DateTime a, DateTime b) {
  final x = a.toLocal();
  final y = b.toLocal();
  return x.year == y.year && x.month == y.month && x.day == y.day;
}

// Unicode property escapes are valid here because of `unicode: true`, which the lint does not see.
final _emojiOnly = RegExp(
  // Unicode property escapes are valid with `unicode: true`, which the lint does not take into account.
  // ignore: valid_regexps
  r'^(?:\p{Extended_Pictographic}|\p{Emoji_Modifier}|\u200D|\uFE0F|\s)+$',
  unicode: true,
);

/// Up to three emoji and nothing else: shown large, without a bubble.
bool isJustEmoji(String text) =>
    text.isNotEmpty && text.characters.length <= 3 && _emojiOnly.hasMatch(text);

/// One message with whatever belongs around it: the day above, the time below.
class _MessageRow extends StatelessWidget {
  const _MessageRow({
    required this.message,
    required this.previous,
    required this.next,
    required this.seenAt,
    required this.onRetry,
    required this.onDiscard,
    super.key,
  });

  final IntroMessage message;
  final IntroMessage? previous;
  final IntroMessage? next;

  /// When the other member last looked, given only for this member's newest message.
  final DateTime? seenAt;
  final VoidCallback onRetry;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final m = message;
    final prev = previous;
    final after = next;
    final newDay = prev == null || !_sameDay(prev.createdAt, m.createdAt);
    final joinsPrev =
        !newDay && prev.mine == m.mine && m.createdAt.difference(prev.createdAt) < _groupGap;
    final joinsNext =
        after != null &&
        after.mine == m.mine &&
        _sameDay(after.createdAt, m.createdAt) &&
        after.createdAt.difference(m.createdAt) < _groupGap;
    final failed = m.id.startsWith(failedPrefix);
    final sending = !failed && m.id.startsWith('local-');
    final read = seenAt;
    final seen = read != null && !read.isBefore(m.createdAt);

    // Messages sent together read as one: the corners between them tighten.
    const round = Radius.circular(20);
    const tight = Radius.circular(6);
    final mine = m.mine;
    final corners = BorderRadius.only(
      topLeft: !mine && joinsPrev ? tight : round,
      topRight: mine && joinsPrev ? tight : round,
      bottomLeft: !mine ? tight : round,
      bottomRight: mine ? tight : round,
    );
    final big = isJustEmoji(m.body);
    var bubble = big
        ? SelectableText(m.body, style: const TextStyle(fontSize: 44, height: 1.2))
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
            decoration: BoxDecoration(
              color: mine ? theme.colorScheme.primary : AppColors.surface,
              borderRadius: corners,
            ),
            child: SelectableText(
              m.body,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: mine ? theme.colorScheme.onPrimary : AppColors.foreground,
              ),
            ),
          );
    bubble = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
      child: Opacity(opacity: sending || failed ? 0.6 : 1, child: bubble),
    );
    if (sending && !MediaQuery.disableAnimationsOf(context)) {
      bubble = TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutBack,
        builder: (_, t, child) =>
            Transform.scale(scale: 0.85 + 0.15 * t, alignment: Alignment.bottomRight, child: child),
        child: bubble,
      );
    }

    final small = theme.textTheme.labelSmall?.copyWith(color: AppColors.mutedForeground);
    return Column(
      crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        if (newDay)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Gap.lg),
            child: Center(
              child: Text(Format.chatDay(m.createdAt.toLocal()), style: theme.textTheme.labelSmall),
            ),
          ),
        Padding(
          padding: EdgeInsets.only(top: joinsPrev ? 2 : Gap.md),
          child: bubble,
        ),
        if (failed)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 16, color: AppColors.destructive),
              const SizedBox(width: 6),
              Text('Not sent', style: small?.copyWith(color: AppColors.destructive)),
              TextButton(onPressed: onRetry, child: const Text('Try again')),
              TextButton(
                onPressed: onDiscard,
                style: TextButton.styleFrom(foregroundColor: AppColors.mutedForeground),
                child: const Text('Delete'),
              ),
            ],
          )
        else if (!joinsNext)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              sending
                  ? 'Sending…'
                  : '${Format.time(m.createdAt)}${seen ? ' · Seen ${Format.time(read)}' : ''}',
              style: small,
            ),
          ),
      ],
    );
  }
}

/// The privacy line and the note the conversation began with.
class _Intro extends StatelessWidget {
  const _Intro({required this.item, required this.firstMessage});

  final IntroItem item;
  final bool firstMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final other = item.other;
    final note = (item.reason ?? '').isEmpty
        ? null
        : Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: Gap.md),
            padding: const EdgeInsets.all(Gap.md),
            color: AppColors.muted,
            child: Text(
              '${item.mine ? 'Your note' : '${other.firstName}’s note'}: “${item.reason}”',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontStyle: FontStyle.italic,
                color: AppColors.mutedForeground,
              ),
            ),
          );
    return Column(
      children: [
        if (firstMessage) ...[
          const SizedBox(height: Gap.xl),
          PersonAvatar(name: other.name, photoUrl: other.photoUrl, size: 72),
          const SizedBox(height: Gap.md),
          Text(
            "You're connected with ${other.name}",
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          if (other.headline != null)
            Text(other.headline!, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
        ],
        const SizedBox(height: Gap.md),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(Icons.lock_outline, size: 14, color: AppColors.mutedForeground),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Text(
                "Private between you two. Administrators can't read this unless someone reports it. "
                'Never send money to someone you only know from here.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
        ?note,
      ],
    );
  }
}

class _Starters extends StatelessWidget {
  const _Starters({required this.first, required this.onPick});

  final String first;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Gap.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Say hello to start the conversation',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: Gap.sm),
        for (final s in chatStarters(first))
          Padding(
            padding: const EdgeInsets.only(top: Gap.sm),
            child: OutlinedButton(
              onPressed: () => onPick(s),
              style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft),
              child: Text(s, style: Theme.of(context).textTheme.bodyMedium),
            ),
          ),
      ],
    ),
  );
}

/// Why nothing can be sent, and what the member can do about it.
class _ClosedNotice extends ConsumerStatefulWidget {
  const _ClosedNotice({required this.item});

  final IntroItem item;

  @override
  ConsumerState<_ClosedNotice> createState() => _ClosedNoticeState();
}

class _ClosedNoticeState extends ConsumerState<_ClosedNotice> {
  bool _busy = false;

  Future<void> _do(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      _say(messenger, done);
    } on Object catch (e, stack) {
      _say(messenger, ApiException.messageFor(e, stack), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = widget.item;
    final other = item.other;
    final first = other.firstName;
    final actions = ref.read(introActionsProvider);
    final (String title, String text, Widget? action) = switch (item.condition) {
      IntroCondition.ended when item.endedByMe => (
        'You ended this conversation',
        'Your messages are kept. Pick it up again whenever you like.',
        FilledButton(
          onPressed: _busy
              ? null
              : () => _do(() => actions.resume(item.id, other.id), 'Conversation resumed.'),
          child: Text(_busy ? 'Resuming…' : 'Resume'),
        ),
      ),
      IntroCondition.ended => (
        '$first ended this conversation',
        'You can still read it. To talk again, ask $first to reopen it.',
        IntroduceButton(memberId: other.id, person: other),
      ),
      IntroCondition.blocked => (
        'You blocked $first',
        "You won't get messages from them or send any. You can still read what was said.",
        OutlinedButton(
          onPressed: _busy
              ? null
              : () => _do(
                  () => actions.unblock(item.id, other.id),
                  'Unblocked. You can message each other again.',
                ),
          child: Text(_busy ? 'Unblocking…' : 'Unblock'),
        ),
      ),
      _ => ("You can't send messages here right now", 'You can still read the conversation.', null),
    };
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.md, Gap.page, Gap.md),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: theme.textTheme.titleSmall),
            const SizedBox(height: 2),
            Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
            ),
            if (action != null) ...[const SizedBox(height: Gap.md), action],
          ],
        ),
      ),
    );
  }
}

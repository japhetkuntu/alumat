import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/state/drafts.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/confirm.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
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

  @override
  void initState() {
    super.initState();
    // New messages arrive while the chat is open. Polling stops on its own once nothing can be sent.
    _poll = Timer.periodic(const Duration(seconds: 5), (_) {
      final detail = ref.read(conversationProvider(widget.id)).value;
      if (detail == null || !detail.canSend) return;
      unawaited(
        ref.read(conversationProvider(widget.id).notifier).poll().catchError((Object _) {}),
      );
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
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
                'The administrators will see your reason and the latest messages. ${other.firstName} isn’t told who reported it.',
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
  bool _loadingOlder = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() {
      _drafts['chat:$_id'] = _text.text;
      setState(() {});
    });
    _scroll.addListener(_maybeLoadOlder);
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    _scroll.dispose();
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

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    _text.clear();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(conversationProvider(_id).notifier).send(body);
      if (_scroll.hasClients) {
        await _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    } on Object catch (e, stack) {
      // Put the words back so nothing typed is lost.
      if (_text.text.isEmpty) _text.text = body;
      _say(messenger, ApiException.messageFor(e, stack), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = widget.detail;
    final item = detail.item;
    final messages = detail.messages;
    final first = item.other.firstName;

    // Built oldest first, then reversed so the list starts at the newest.
    final rows = <Widget>[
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
      ..._bubbles(messages, detail.otherReadAt),
    ];

    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: _scroll,
            reverse: true,
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.md, Gap.page, Gap.md),
            children: rows.reversed.toList(),
          ),
        ),
        if (detail.canSend)
          _Composer(controller: _text, focus: _focus, first: first, onSend: _send)
        else
          _ClosedNotice(item: item),
      ],
    );
  }

  List<Widget> _bubbles(List<IntroMessage> messages, DateTime? otherReadAt) {
    final theme = Theme.of(context);
    final own = messages.where((m) => m.mine && !m.id.startsWith('local-'));
    final lastOwn = own.isEmpty ? null : own.last.id;
    final out = <Widget>[];
    for (var i = 0; i < messages.length; i++) {
      final m = messages[i];
      final prev = i > 0 ? messages[i - 1] : null;
      final next = i < messages.length - 1 ? messages[i + 1] : null;
      final local = m.createdAt.toLocal();
      bool sameDay(DateTime a, DateTime b) {
        final x = a.toLocal();
        final y = b.toLocal();
        return x.year == y.year && x.month == y.month && x.day == y.day;
      }

      final newDay = prev == null || !sameDay(prev.createdAt, m.createdAt);
      final joinsPrev =
          !newDay && prev.mine == m.mine && m.createdAt.difference(prev.createdAt) < _groupGap;
      final joinsNext =
          next != null &&
          next.mine == m.mine &&
          sameDay(next.createdAt, m.createdAt) &&
          next.createdAt.difference(m.createdAt) < _groupGap;
      final sending = m.id.startsWith('local-');
      final seen = m.id == lastOwn && otherReadAt != null && !otherReadAt.isBefore(m.createdAt);

      if (newDay) {
        out.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Gap.lg),
            child: Center(child: Text(Format.chatDay(local), style: theme.textTheme.labelSmall)),
          ),
        );
      }
      out.add(
        Padding(
          padding: EdgeInsets.only(top: joinsPrev ? 2 : Gap.md),
          child: Align(
            alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
              child: Opacity(
                opacity: sending ? 0.6 : 1,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(
                    color: m.mine ? theme.colorScheme.primary : AppColors.surface,
                    borderRadius: BorderRadius.circular(Corner.card),
                  ),
                  child: SelectableText(
                    m.body,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: m.mine ? theme.colorScheme.onPrimary : AppColors.foreground,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      if (!joinsNext) {
        out.add(
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              sending
                  ? 'Sending…'
                  : '${Format.time(m.createdAt)}${seen ? ' · Seen ${Format.time(otherReadAt)}' : ''}',
              textAlign: m.mine ? TextAlign.right : TextAlign.left,
              style: theme.textTheme.labelSmall?.copyWith(color: AppColors.mutedForeground),
            ),
          ),
        );
      }
    }
    return out;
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

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focus,
    required this.first,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final String first;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final empty = controller.text.trim().isEmpty;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.sm, Gap.sm),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focus,
                minLines: 1,
                maxLines: 5,
                maxLength: introMessageMax,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(hintText: 'Message $first', counterText: ''),
              ),
            ),
            const SizedBox(width: Gap.sm),
            IconButton.filled(
              tooltip: 'Send message',
              style: IconButton.styleFrom(
                shape: const CircleBorder(),
                fixedSize: const Size.square(48),
              ),
              onPressed: empty ? null : onSend,
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ),
    );
  }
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

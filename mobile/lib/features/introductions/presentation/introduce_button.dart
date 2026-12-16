import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/state/drafts.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/introductions/domain/introduction_models.dart';
import 'package:alumunion_app/features/introductions/presentation/introductions_providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// What a member can do about an introduction with [memberId]: ask, see the request is waiting, reply,
/// open the chat, resume or unblock. Shows nothing for themselves or someone who can't be asked.
class IntroduceButton extends ConsumerStatefulWidget {
  const IntroduceButton({required this.memberId, required this.person, super.key});

  final String memberId;
  final IntroPerson person;

  @override
  ConsumerState<IntroduceButton> createState() => _IntroduceButtonState();
}

class _IntroduceButtonState extends ConsumerState<IntroduceButton> {
  bool _busy = false;

  Future<void> _do(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: ToastContent(done)));
    } on Object catch (e, stack) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: ToastContent.error(ApiException.messageFor(e, stack))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(introStateProvider(widget.memberId)).value;
    if (state == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final first = widget.person.firstName;
    final actions = ref.read(introActionsProvider);
    final id = state.introductionId;

    Widget note(String title, String text, Widget action) => Container(
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 2),
          Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground)),
          const SizedBox(height: Gap.sm),
          action,
        ],
      ),
    );

    return switch (state.state) {
      IntroStateKind.self || IntroStateKind.unavailable => const SizedBox.shrink(),
      IntroStateKind.connected when id != null => FilledButton.icon(
        onPressed: () => context.push(Routes.conversation(id)),
        icon: const Icon(Icons.chat_bubble_outline, size: 18),
        label: Text('Open your chat with $first'),
      ),
      IntroStateKind.incoming when id != null => FilledButton.icon(
        onPressed: () => context.push(Routes.conversation(id)),
        icon: const Icon(Icons.chat_bubble_outline, size: 18),
        label: Text('$first would like to connect: reply'),
      ),
      IntroStateKind.pending => note(
        'Request sent${state.askedAt != null ? ' ${Format.ago(state.askedAt!)}' : ''}',
        "$first will see your note and can accept or decline. You'll be told when they accept.",
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: _busy || id == null
                ? null
                : () => _do(() => actions.withdraw(id, widget.memberId), 'Request withdrawn.'),
            child: Text(_busy ? 'Withdrawing…' : 'Withdraw request'),
          ),
        ),
      ),
      IntroStateKind.resumable when id != null => note(
        'You ended your conversation with $first',
        'Your messages are kept. Pick it up again whenever you like.',
        FilledButton(
          onPressed: _busy
              ? null
              : () => _do(
                  () => actions.resume(id, widget.memberId),
                  'Conversation with $first resumed.',
                ),
          child: Text(_busy ? 'Resuming…' : 'Resume conversation'),
        ),
      ),
      IntroStateKind.blocked => note(
        'You blocked $first',
        "Neither of you can message the other. They weren't told.",
        OutlinedButton(
          onPressed: _busy
              ? null
              : () => _do(() => actions.unblock(id, widget.memberId), '$first unblocked.'),
          child: Text(_busy ? 'Unblocking…' : 'Unblock $first'),
        ),
      ),
      _ => FilledButton.icon(
        onPressed: () => showIntroduceSheet(
          context,
          memberId: widget.memberId,
          person: widget.person,
          reconnect: state.state == IntroStateKind.reconnectable,
        ),
        icon: const Icon(Icons.chat_bubble_outline, size: 18),
        label: Text(
          state.state == IntroStateKind.reconnectable
              ? 'Ask $first to reopen your conversation'
              : 'Ask $first for an introduction',
        ),
      ),
    };
  }
}

/// Asks for a short note, then sends the request.
Future<void> showIntroduceSheet(
  BuildContext context, {
  required String memberId,
  required IntroPerson person,
  bool reconnect = false,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _IntroduceSheet(memberId: memberId, person: person, reconnect: reconnect),
);

class _IntroduceSheet extends ConsumerStatefulWidget {
  const _IntroduceSheet({required this.memberId, required this.person, required this.reconnect});

  final String memberId;
  final IntroPerson person;
  final bool reconnect;

  @override
  ConsumerState<_IntroduceSheet> createState() => _IntroduceSheetState();
}

class _IntroduceSheetState extends ConsumerState<_IntroduceSheet> {
  late final Map<String, String> _drafts = ref.read(draftsProvider);
  late final _reason = TextEditingController(text: _drafts[_draftKey]);
  bool _busy = false;
  bool _sent = false;
  String? _sentId;
  String? _error;

  String get _draftKey => 'introduction:${widget.memberId}';

  @override
  void initState() {
    super.initState();
    _reason.addListener(() {
      _drafts[_draftKey] = _reason.text;
      setState(() {});
    });
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _addStarter(String s) {
    final now = _reason.text.trim();
    final text = (now.isEmpty ? s : '$now $s');
    _reason.text = text.length > introReasonMax ? text.substring(0, introReasonMax) : text;
    _reason.selection = TextSelection.collapsed(offset: _reason.text.length);
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final state = await ref.read(introActionsProvider).ask(widget.memberId, _reason.text);
      _drafts.remove(_draftKey);
      if (mounted) {
        setState(() {
          _sent = true;
          _sentId = state.introductionId;
        });
      }
    } on Object catch (e, stack) {
      if (mounted) setState(() => _error = ApiException.messageFor(e, stack));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Takes the request straight back and returns to the note, still as it was written.
  Future<void> _undo(String id) async {
    final note = _reason.text;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(introActionsProvider).withdraw(id, widget.memberId);
      _drafts[_draftKey] = note;
      if (mounted) {
        setState(() {
          _sent = false;
          _sentId = null;
        });
      }
    } on Object catch (e, stack) {
      if (mounted) setState(() => _error = ApiException.messageFor(e, stack));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final person = widget.person;
    final first = person.firstName;
    final length = _reason.text.trim().length;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: _sent
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Request sent', style: theme.textTheme.titleLarge),
                    const SizedBox(height: Gap.xs),
                    Text(
                      "$first will see your note and can accept or decline. We'll let you know when they accept.",
                      style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: Gap.md),
                      Text(_error!, style: const TextStyle(color: AppColors.destructive)),
                    ],
                    const SizedBox(height: Gap.lg),
                    FilledButton(
                      onPressed: _busy ? null : () => Navigator.pop(context),
                      child: const Text('Done'),
                    ),
                    const SizedBox(height: Gap.sm),
                    OutlinedButton(
                      onPressed: () {
                        final router = GoRouter.of(context);
                        Navigator.pop(context);
                        router.go(Routes.connectionsRequests);
                      },
                      child: const Text('See your requests'),
                    ),
                    if (_sentId case final id?) ...[
                      const SizedBox(height: Gap.sm),
                      TextButton(
                        onPressed: _busy ? null : () => _undo(id),
                        child: Text(_busy ? 'Taking it back…' : 'Changed your mind? Undo'),
                      ),
                    ],
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.reconnect
                          ? 'Ask $first to reopen your conversation'
                          : 'Ask $first for an introduction',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: Gap.md),
                    Row(
                      children: [
                        PersonAvatar(name: person.name, photoUrl: person.photoUrl, size: 44),
                        const SizedBox(width: Gap.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(person.name, style: theme.textTheme.titleSmall),
                              if (person.headline != null)
                                Text(person.headline!, style: theme.textTheme.bodySmall),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.lg),
                    Text(
                      "Say why you'd like to connect. $first sees this note first, and nothing else about you is "
                      'shared until they accept.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
                    ),
                    const SizedBox(height: Gap.md),
                    TextField(
                      controller: _reason,
                      autofocus: true,
                      minLines: 3,
                      maxLines: 6,
                      maxLength: introReasonMax,
                      maxLengthEnforcement: MaxLengthEnforcement.enforced,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Your note',
                        hintText: "Same programme, 2014, and I'm moving into data work. I'd value your advice.",
                        alignLabelWithHint: true,
                      ),
                    ),
                    Wrap(
                      spacing: Gap.sm,
                      runSpacing: Gap.sm,
                      children: [
                        for (final s in widget.reconnect ? reconnectStarters : introStarters)
                          Material(
                            color: AppColors.muted,
                            borderRadius: BorderRadius.circular(Corner.control),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => _addStarter(s),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                child: Text(s, style: theme.textTheme.bodySmall),
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: Gap.md),
                      Text(_error!, style: const TextStyle(color: AppColors.destructive)),
                      // Too many waiting: the way out is to take one back, so go to them.
                      if (_error!.contains('waiting for an answer'))
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () {
                              final router = GoRouter.of(context);
                              Navigator.pop(context);
                              router.go(Routes.connectionsRequests);
                            },
                            child: const Text('See the requests you’ve sent'),
                          ),
                        ),
                    ],
                    const SizedBox(height: Gap.lg),
                    FilledButton(
                      onPressed: _busy || length < introReasonMin ? null : _send,
                      child: Text(_busy ? 'Sending…' : 'Send request'),
                    ),
                    const SizedBox(height: Gap.xs),
                    TextButton(
                      onPressed: _busy ? null : () => Navigator.pop(context),
                      child: const Text('Not now'),
                    ),
                    if (length < introReasonMin)
                      Padding(
                        padding: const EdgeInsets.only(top: Gap.sm),
                        child: Text(
                          'Write at least $introReasonMin characters.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

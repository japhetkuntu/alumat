import 'dart:async';

import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/communities/data/leader_repository.dart';
import 'package:alumunion_app/features/communities/domain/community_models.dart';
import 'package:alumunion_app/features/communities/presentation/communities_providers.dart';
import 'package:alumunion_app/features/events/presentation/events_providers.dart';
import 'package:alumunion_app/features/news/presentation/news_providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// What a leader can do for their group from the phone, limited to what their role allows.
class LeaderTools extends ConsumerWidget {
  const LeaderTools({required this.community, super.key});

  final Community community;

  void _open(BuildContext context, Widget page) => Navigator.of(
    context,
    rootNavigator: true,
  ).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => page)).ignore();

  Future<void> _invite(BuildContext context, WidgetRef ref) async {
    final institution = ref.read(sessionControllerProvider).value?.current?.institution;
    if (institution == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    try {
      final code = await ref.read(leaderRepositoryProvider).inviteCode(community.id);
      final link = ref
          .read(appConfigProvider)
          .institutionWebUrl(
            institution.slug,
            Uri(
              path: 'register',
              queryParameters: {'ref': code, 'community': community.id},
            ).toString(),
          );
      await SharePlus.instance.share(
        ShareParams(
          text: 'Join ${community.name} on ${institution.name}: $link',
          subject: 'Join ${community.name}',
          sharePositionOrigin: origin,
        ),
      );
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: ToastContent.error(e.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!community.isLeader) return const SizedBox.shrink();
    final group = ref.watch(ledCommunityProvider(community.id)).value;
    Widget row(IconData icon, String label, VoidCallback onTap) => ListTile(
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(label),
      trailing: const Icon(Icons.chevron_right, size: 20),
      onTap: onTap,
    );
    return Padding(
      padding: const EdgeInsets.only(top: Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader('Lead this group'),
          PanelList(
            children: [
              if (group?.canMessage ?? false)
                row(
                  Icons.campaign_rounded,
                  'Message everyone',
                  () => _open(context, _MessageForm(group: group!, name: community.name)),
                ),
              if (group?.canCreateEvents ?? false)
                row(
                  Icons.event_rounded,
                  'Create an event',
                  () => _open(context, _EventForm(group: group!, name: community.name)),
                ),
              if (group?.canPostNews ?? false)
                row(
                  Icons.article_rounded,
                  'Post news',
                  () => _open(context, _NewsForm(group: group!, name: community.name)),
                ),
              row(Icons.person_add_rounded, 'Invite people', () => _invite(context, ref)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Sending, with the button busy meanwhile and the server's words if it says no.
mixin _Sends<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool busy = false;
  String? error;

  Future<void> send(Future<void> Function() action, String done) async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      unawaited(HapticFeedback.mediumImpact());
      if (!mounted) return;
      // Not maybePop: the discard guard would ask about text that has just been sent.
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: ToastContent(done)));
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e.message;
        });
      }
    }
  }

  void refuse(String message) => setState(() => error = message);
}

class _MessageForm extends ConsumerStatefulWidget {
  const _MessageForm({required this.group, required this.name});

  final LedGroup group;
  final String name;

  @override
  ConsumerState<_MessageForm> createState() => _MessageFormState();
}

class _MessageFormState extends ConsumerState<_MessageForm> with _Sends {
  final _text = TextEditingController();
  late final Future<MessageAllowance> _allowance = ref
      .read(leaderRepositoryProvider)
      .allowance(widget.group);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _allowance,
    builder: (context, snapshot) {
      final a = snapshot.data;
      final spent = a != null && a.leftToday <= 0;
      return FormPage(
        title: 'Message everyone',
        subtitle: a == null
            ? 'Everyone in ${widget.name} gets this as a notification.'
            : '${a.recipients} ${a.recipients == 1 ? 'person' : 'people'} in ${widget.name} '
                  '${a.recipients == 1 ? 'gets' : 'get'} this as a notification. '
                  '${spent ? "You've sent today's messages. Try again tomorrow." : 'You can send ${a.leftToday} more today.'}',
        guard: [_text],
        children: [
          TextField(
            controller: _text,
            enabled: !busy,
            autofocus: true,
            minLines: 4,
            maxLines: 8,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Meeting moved to Saturday at 4pm…'),
          ),
          const SizedBox(height: Gap.lg),
          FormError(error),
          BusyButton(
            label: 'Send',
            busy: busy,
            onPressed: spent
                ? null
                : () {
                    final text = _text.text.trim();
                    if (text.isEmpty) return refuse('Write a message first.');
                    unawaited(
                      send(
                        () => ref.read(leaderRepositoryProvider).message(widget.group, text),
                        'Message sent',
                      ),
                    );
                  },
          ),
        ],
      );
    },
  );
}

class _NewsForm extends ConsumerStatefulWidget {
  const _NewsForm({required this.group, required this.name});

  final LedGroup group;
  final String name;

  @override
  ConsumerState<_NewsForm> createState() => _NewsFormState();
}

class _NewsFormState extends ConsumerState<_NewsForm> with _Sends {
  final _title = TextEditingController();
  final _text = TextEditingController();

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  void _post() {
    final title = _title.text.trim();
    final text = _text.text.trim();
    if (title.isEmpty) return refuse('Give the post a title.');
    if (text.isEmpty) return refuse('Write something to share.');
    unawaited(
      send(() async {
        await ref.read(leaderRepositoryProvider).postNews(widget.group, title: title, text: text);
        ref
          ..invalidate(groupNewsProvider(widget.group.id))
          ..invalidate(newsListProvider);
      }, 'Posted to ${widget.name}'),
    );
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Post news',
    subtitle: 'Only members of ${widget.name} will see it.',
    guard: [_title, _text],
    children: [
      TextField(
        controller: _title,
        enabled: !busy,
        maxLength: 200,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(labelText: 'Title', counterText: ''),
      ),
      const SizedBox(height: Gap.md),
      TextField(
        controller: _text,
        enabled: !busy,
        minLines: 6,
        maxLines: 14,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: "What's the news?", alignLabelWithHint: true),
      ),
      const SizedBox(height: Gap.lg),
      FormError(error),
      BusyButton(label: 'Post', busy: busy, onPressed: _post),
    ],
  );
}

class _EventForm extends ConsumerStatefulWidget {
  const _EventForm({required this.group, required this.name});

  final LedGroup group;
  final String name;

  @override
  ConsumerState<_EventForm> createState() => _EventFormState();
}

class _EventFormState extends ConsumerState<_EventForm> with _Sends {
  final _title = TextEditingController();
  final _venue = TextEditingController();
  final _about = TextEditingController();
  DateTime? _date;
  TimeOfDay? _time;

  @override
  void dispose() {
    _title.dispose();
    _venue.dispose();
    _about.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      firstDate: today,
      lastDate: DateTime(today.year + 3),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showTimePicker(
      context: context,
      initialTime: _time ?? const TimeOfDay(hour: 17, minute: 0),
    );
    if (picked != null) setState(() => _time = picked);
  }

  void _create() {
    final title = _title.text.trim();
    final venue = _venue.text.trim();
    final date = _date;
    final time = _time;
    if (title.isEmpty) return refuse('Give the event a name.');
    if (date == null || time == null) return refuse('Choose the date and the time.');
    if (venue.isEmpty) return refuse('Say where it is.');
    final start = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (!start.isAfter(DateTime.now())) return refuse('Choose a time that is still ahead.');
    unawaited(
      send(() async {
        await ref
            .read(leaderRepositoryProvider)
            .createEvent(
              widget.group,
              title: title,
              venue: venue,
              start: start,
              description: _about.text.trim(),
            );
        ref
          ..invalidate(communityEventsProvider(widget.group.id))
          ..invalidate(eventListProvider);
      }, 'Event created'),
    );
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Create an event',
    subtitle: 'A free event for members of ${widget.name}.',
    guard: [_title, _venue, _about],
    guardAlso: _date != null || _time != null,
    children: [
      TextField(
        controller: _title,
        enabled: !busy,
        maxLength: 150,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(labelText: 'Event name', counterText: ''),
      ),
      const SizedBox(height: Gap.md),
      PanelList(
        children: [
          ListTile(
            leading: const Icon(Icons.calendar_today_rounded),
            title: Text(_date == null ? 'Choose a date' : Format.date(_date!)),
            onTap: busy ? null : _pickDate,
          ),
          ListTile(
            leading: const Icon(Icons.schedule_rounded),
            title: Text(_time == null ? 'Choose a time' : _time!.format(context)),
            onTap: busy ? null : _pickTime,
          ),
        ],
      ),
      const SizedBox(height: Gap.md),
      TextField(
        controller: _venue,
        enabled: !busy,
        maxLength: 200,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(labelText: 'Where', counterText: ''),
      ),
      const SizedBox(height: Gap.md),
      TextField(
        controller: _about,
        enabled: !busy,
        minLines: 3,
        maxLines: 8,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Details (optional)',
          alignLabelWithHint: true,
        ),
      ),
      const SizedBox(height: Gap.lg),
      FormError(error),
      BusyButton(label: 'Create event', busy: busy, onPressed: _create),
    ],
  );
}

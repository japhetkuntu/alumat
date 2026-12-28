import 'dart:async';

import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/state/drafts.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/confirm.dart';
import 'package:alumunion_app/core/widgets/lines_text.dart';
import 'package:alumunion_app/core/widgets/links.dart';
import 'package:alumunion_app/core/widgets/load_more.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/mentorship/domain/mentorship_models.dart';
import 'package:alumunion_app/features/mentorship/presentation/mentorship_providers.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_bell.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void _say(ScaffoldMessengerState messenger, String text, {bool error = false}) => messenger
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: error ? ToastContent.error(text) : ToastContent(text)));

/// Find a mentor, follow the requests you sent, and (as a mentor) answer the ones you receive.
class MentorshipScreen extends ConsumerStatefulWidget {
  const MentorshipScreen({super.key});

  @override
  ConsumerState<MentorshipScreen> createState() => _MentorshipScreenState();
}

class _MentorshipScreenState extends ConsumerState<MentorshipScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final waiting = (ref.watch(incomingMentorshipRequestsProvider).value ?? const [])
        .where((r) => r.isPending)
        .length;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mentorship'),
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelStyle: theme.textTheme.labelLarge,
          indicatorColor: theme.colorScheme.primary,
          indicatorSize: TabBarIndicatorSize.tab,
          tabs: [
            const Tab(text: 'Mentors'),
            const Tab(text: 'Requests you sent'),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Mentoring'),
                  if (waiting > 0) ...[const SizedBox(width: Gap.sm), UnreadCount(waiting)],
                ],
              ),
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _FindTab(onRequested: () => _tabs.animateTo(1)),
          _RequestsTab(onFind: () => _tabs.animateTo(0)),
          const _MentoringTab(),
        ],
      ),
    );
  }
}

class _FindTab extends ConsumerStatefulWidget {
  const _FindTab({required this.onRequested});

  final VoidCallback onRequested;

  @override
  ConsumerState<_FindTab> createState() => _FindTabState();
}

class _FindTabState extends ConsumerState<_FindTab> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';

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

  Future<void> _refresh() async {
    ref
      ..invalidate(mentorListProvider(_query))
      ..invalidate(myMentorshipRequestsProvider);
    await ref.read(mentorListProvider(_query).future);
  }

  @override
  Widget build(BuildContext context) {
    final mentors = ref.watch(mentorListProvider(_query));
    final requests = ref.watch(myMentorshipRequestsProvider).value ?? const [];
    final me = ref.watch(sessionControllerProvider).value?.current?.member.id;
    final theme = Theme.of(context);
    return RefreshIndicator.adaptive(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.md, Gap.page, Gap.xxl),
        children: [
          Text(
            'Members who offer their time to guide others. Ask one for help with your career, studies or a skill.',
            style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
          ),
          const SizedBox(height: Gap.md),
          TextField(
            controller: _search,
            onChanged: _onSearch,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              hintText: 'Search by name or area',
              prefixIcon: Icon(Icons.search, color: AppColors.mutedForeground),
            ),
          ),
          const SizedBox(height: Gap.md),
          switch (mentors) {
            // Your own profile is on the Mentoring tab, not in the list of people to ask.
            AsyncValue(:final value?) when value.items.every((m) => m.memberId == me) => EmptyState(
              scene: _query.isEmpty ? Scene.mentors : Scene.search,
              title: _query.isEmpty
                  ? 'No mentors with a free place right now'
                  : 'No mentors match “$_query”',
              message: _query.isEmpty
                  ? 'Check back soon, or offer to mentor others yourself from the Mentoring tab.'
                  : 'Try a broader word, such as “mining” or “career”.',
            ),
            AsyncValue(:final value?) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final m in value.items.where((m) => m.memberId != me)) ...[
                  _MentorCard(
                    mentor: m,
                    existing: requests
                        .where((r) => r.mentorProfileId == m.id && (r.isPending || r.isAccepted))
                        .firstOrNull,
                    onRequested: widget.onRequested,
                  ),
                  const SizedBox(height: Gap.md),
                ],
                LoadMoreFooter(
                  list: value,
                  onLoadMore: () => ref.read(mentorListProvider(_query).notifier).loadMore(),
                ),
              ],
            ),
            AsyncValue(:final error?) => ErrorState(
              error: error,
              onRetry: _refresh,
              title: "Mentors couldn't load",
            ),
            _ => const LoadingState(Loading.mentors, count: 3),
          },
        ],
      ),
    );
  }
}

class _MentorCard extends StatelessWidget {
  const _MentorCard({required this.mentor, required this.existing, required this.onRequested});

  final MentorProfile mentor;
  final MentorshipRequest? existing;
  final VoidCallback onRequested;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final m = mentor;
    final Widget action;
    if (existing?.isAccepted ?? false) {
      action = const Tag('Your mentor', tone: TagTone.success);
    } else if (existing?.isPending ?? false) {
      action = const Tag('Request sent', tone: TagTone.warning);
    } else {
      action = SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: () async {
            final sent = await showRequestSheet(context, mentor: m);
            if (sent) onRequested();
          },
          child: Text('Ask ${m.firstName} to mentor you'),
        ),
      );
    }
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PersonAvatar(name: m.name, photoUrl: m.memberProfilePictureUrl, size: 56),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LinesText(m.name, lines: 1, style: theme.textTheme.titleMedium),
                    LinesText(
                      m.area,
                      lines: 1,
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.primary),
                    ),
                    Text(m.placesLabel, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Gap.md),
          LinesText((m.bio ?? '').trim(), lines: 4, style: theme.textTheme.bodyMedium),
          const SizedBox(height: Gap.md),
          // A tag takes the button's height, so a card you have asked ends level with the rest.
          Container(
            constraints: const BoxConstraints(minHeight: 54),
            alignment: Alignment.centerLeft,
            child: action,
          ),
        ],
      ),
    );
  }
}

/// Asks what the mentee wants help with and sends the request. True when it was sent.
Future<bool> showRequestSheet(BuildContext context, {required MentorProfile mentor}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RequestSheet(mentor: mentor),
    ) ??
    false;

class _RequestSheet extends ConsumerStatefulWidget {
  const _RequestSheet({required this.mentor});

  final MentorProfile mentor;

  @override
  ConsumerState<_RequestSheet> createState() => _RequestSheetState();
}

class _RequestSheetState extends ConsumerState<_RequestSheet> {
  late final _area = TextEditingController(text: widget.mentor.area);
  late final Map<String, String> _drafts = ref.read(draftsProvider);
  late final _message = TextEditingController(text: _drafts[_draftKey]);
  bool _busy = false;
  String? _error;

  String get _draftKey => 'mentor:${widget.mentor.id}';

  @override
  void initState() {
    super.initState();
    _area.addListener(() => setState(() {}));
    _message.addListener(() => _drafts[_draftKey] = _message.text);
  }

  @override
  void dispose() {
    _area.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ref
          .read(mentorshipActionsProvider)
          .request(widget.mentor, area: _area.text, message: _message.text);
      _drafts.remove(_draftKey);
      navigator.pop(true);
      _say(messenger, "Request sent. You'll be told when ${widget.mentor.firstName} answers.");
    } on Object catch (e, stack) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = ApiException.messageFor(e, stack);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final m = widget.mentor;
    final ok = _area.text.trim().length >= mentorAreaMin;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Ask ${m.firstName} to mentor you', style: theme.textTheme.titleLarge),
              const SizedBox(height: Gap.md),
              Row(
                children: [
                  PersonAvatar(name: m.name, photoUrl: m.memberProfilePictureUrl, size: 44),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.name, style: theme.textTheme.titleSmall),
                        Text(m.area, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.lg),
              TextField(
                controller: _area,
                maxLength: mentorAreaMax,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'What would you like help with?',
                  hintText: 'For example, moving into mine planning',
                ),
              ),
              TextField(
                controller: _message,
                minLines: 3,
                maxLines: 6,
                maxLength: mentorTextMax,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'A note to introduce yourself (optional)',
                  hintText: 'Where you are now and what you hope to gain.',
                  alignLabelWithHint: true,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: Gap.sm),
                Text(_error!, style: const TextStyle(color: AppColors.destructive)),
              ],
              const SizedBox(height: Gap.md),
              FilledButton(
                onPressed: _busy || !ok ? null : _send,
                child: Text(_busy ? 'Sending…' : 'Send request'),
              ),
              const SizedBox(height: Gap.sm),
              Text(
                '${m.firstName} sees your name, photo and note. If they accept, you get their contact details.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RequestsTab extends ConsumerWidget {
  const _RequestsTab({required this.onFind});

  final VoidCallback onFind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(myMentorshipRequestsProvider);
    Future<void> refresh() async {
      ref.invalidate(myMentorshipRequestsProvider);
      await ref.read(myMentorshipRequestsProvider.future);
    }

    return RefreshIndicator.adaptive(
      onRefresh: refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.md, Gap.page, Gap.xxl),
        children: [
          switch (requests) {
            AsyncValue(:final value?) when value.isEmpty => EmptyState(
              scene: Scene.mentorRequests,
              steps: const [
                'Pick a mentor whose path interests you',
                'Tell them what you would like help with',
                'If they accept, you see how to reach them',
              ],
              title: "You haven't asked anyone yet",
              message: 'Requests you send show here with their status. Once a mentor accepts, their contact details appear here too.',
              action: 'Find a mentor',
              onAction: onFind,
            ),
            AsyncValue(:final value?) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final r in value) ...[
                  _MyRequestCard(request: r),
                  const SizedBox(height: Gap.md),
                ],
              ],
            ),
            AsyncValue(:final error?) => ErrorState(
              error: error,
              onRetry: refresh,
              title: "Your requests couldn't load",
            ),
            _ => const LoadingState(Loading.serviceRequests, count: 2),
          },
        ],
      ),
    );
  }
}

TagTone _tone(MentorshipRequest r) => switch (r.status) {
  'Accepted' => TagTone.success,
  'Pending' => TagTone.warning,
  _ => TagTone.neutral,
};

class _MyRequestCard extends ConsumerWidget {
  const _MyRequestCard({required this.request});

  final MentorshipRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final r = request;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PersonAvatar(name: r.mentorName, photoUrl: r.mentorProfilePictureUrl, size: 48),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.mentorName, style: theme.textTheme.titleSmall),
                    Text(r.area, style: theme.textTheme.bodyMedium),
                    Text('Asked ${Format.ago(r.createdAt)}', style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              Tag(r.statusLabel, tone: _tone(r)),
            ],
          ),
          if (r.isPending) ...[
            const SizedBox(height: Gap.md),
            Text(
              "Waiting for ${r.mentorName.split(' ').first} to answer. You'll be told either way.",
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (r.isAccepted) ...[
            const SizedBox(height: Gap.md),
            if (r.hasContact) ...[
              Text('Get in touch', style: theme.textTheme.labelLarge),
              const SizedBox(height: Gap.sm),
              if ((r.contactPhoneNumber ?? '').isNotEmpty)
                _ContactRow(
                  icon: Icons.call_outlined,
                  label: 'Call',
                  value: r.contactPhoneNumber!,
                  onTap: () =>
                      openSystemLink(context, Uri(scheme: 'tel', path: r.contactPhoneNumber)),
                ),
              if ((r.contactLinkedInUrl ?? '').isNotEmpty)
                _ContactRow(
                  icon: Icons.person_outline,
                  label: 'LinkedIn',
                  value: 'View profile',
                  onTap: () => openLink(
                    context,
                    Uri.parse(r.contactLinkedInUrl!),
                    title: '${r.mentorName} on LinkedIn',
                  ),
                ),
            ] else
              Text(
                "${r.mentorName.split(' ').first} accepted but hasn't added contact details. "
                'Find them in the directory, or ask for an introduction.',
                style: theme.textTheme.bodySmall,
              ),
          ],
        ],
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.sm),
      child: Material(
        color: AppColors.surface,
        shape: const RoundedRectangleBorder(side: BorderSide(color: AppColors.border)),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(icon, size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: theme.textTheme.labelSmall),
                      Text(value, style: theme.textTheme.bodyMedium),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The member's own mentoring: an invitation to apply, the application's status, or (once
/// approved) the requests waiting for an answer.
class _MentoringTab extends ConsumerWidget {
  const _MentoringTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myMentorProfileProvider);
    Future<void> refresh() async {
      ref.invalidate(myMentorProfileProvider);
      await ref.read(myMentorProfileProvider.future);
    }

    final theme = Theme.of(context);
    return RefreshIndicator.adaptive(
      onRefresh: refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.md, Gap.page, Gap.xxl),
        children: switch (profile) {
          AsyncValue(hasValue: true, :final value) when value == null => [
            Text('Give back by mentoring', style: theme.textTheme.titleLarge),
            const SizedBox(height: Gap.sm),
            Text(
              'Share what you have learned with members starting out. You choose your area and how '
              'many people you take on. An administrator reviews your profile before it goes live.',
              style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.mutedForeground),
            ),
            const SizedBox(height: Gap.lg),
            FilledButton(
              onPressed: () => context.push(Routes.mentorApply),
              child: const Text('Become a mentor'),
            ),
          ],
          AsyncValue(:final value?) => [
            _ProfileSummary(profile: value),
            if (value.isApproved) ...[const SizedBox(height: Gap.xl), const _Incoming()],
          ],
          AsyncValue(:final error?) => [
            ErrorState(error: error, onRetry: refresh, title: "Your mentor profile couldn't load"),
          ],
          _ => [
            const SkeletonScope(
              label: 'Loading your mentor profile',
              child: PanelList(children: [SkeletonRow(), SkeletonRow()]),
            ),
          ],
        },
      ),
    );
  }
}

class _ProfileSummary extends StatelessWidget {
  const _ProfileSummary({required this.profile});

  final MentorProfile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = profile;
    final (String tag, TagTone tone, String note) = switch (p.status) {
      'Approved' => (
        'Live',
        TagTone.success,
        '${p.currentMenteeCount} of ${p.maxMentees} places taken. '
            '${p.isFull ? "You're full, so members can't find you until a place frees up." : 'Members can find you and ask for help.'}',
      ),
      'Rejected' => (
        'Not approved',
        TagTone.neutral,
        'Your application was not approved. Update your details and send it again.',
      ),
      _ => (
        'In review',
        TagTone.warning,
        "An administrator is reviewing your profile. You'll be told once it's approved.",
      ),
    };
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Your mentor profile', style: theme.textTheme.titleMedium)),
              Tag(tag, tone: tone),
            ],
          ),
          const SizedBox(height: Gap.sm),
          Text(
            p.area,
            style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.primary),
          ),
          if ((p.bio ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: Gap.xs),
            Text(p.bio!.trim(), style: theme.textTheme.bodyMedium),
          ],
          const SizedBox(height: Gap.md),
          Text(note, style: theme.textTheme.bodySmall),
          if (p.isRejected) ...[
            const SizedBox(height: Gap.md),
            FilledButton(
              onPressed: () => context.push(Routes.mentorApply),
              child: const Text('Update and resubmit'),
            ),
          ],
        ],
      ),
    );
  }
}

class _Incoming extends ConsumerWidget {
  const _Incoming();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final incoming = ref.watch(incomingMentorshipRequestsProvider);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Requests to you'),
        switch (incoming) {
          AsyncValue(:final value?) when value.isEmpty => Text(
            'When a member asks you for guidance, it shows here for you to accept or decline.',
            style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground),
          ),
          AsyncValue(:final value?) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final r in value) ...[_IncomingCard(request: r), const SizedBox(height: Gap.md)],
            ],
          ),
          AsyncValue(:final error?) => Text(ApiException.messageFor(error)),
          _ => const SkeletonScope(
            label: 'Loading requests',
            child: PanelList(children: [SkeletonRow(), SkeletonRow()]),
          ),
        },
      ],
    );
  }
}

class _IncomingCard extends ConsumerStatefulWidget {
  const _IncomingCard({required this.request});

  final MentorshipRequest request;

  @override
  ConsumerState<_IncomingCard> createState() => _IncomingCardState();
}

class _IncomingCardState extends ConsumerState<_IncomingCard> {
  bool _busy = false;

  Future<void> _decide({required bool accept}) async {
    final r = widget.request;
    final first = r.menteeDisplayName.split(' ').first;
    final sure = await askToConfirm(
      context,
      icon: Icons.school_rounded,
      title: accept ? 'Accept $first as a mentee?' : "Decline $first's request?",
      message: accept
          ? '$first is told and gets the contact details on your mentor profile. This takes one of your places.'
          : "$first is told you can't take them on right now.",
      confirm: accept ? 'Accept' : 'Decline',
    );
    if (!sure || !mounted) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(mentorshipActionsProvider).decide(r, accept: accept);
      _say(
        messenger,
        accept ? 'Accepted. $first has been told.' : 'Declined. $first has been told.',
      );
    } on Object catch (e, stack) {
      _say(messenger, ApiException.messageFor(e, stack), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = widget.request;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PersonAvatar(
                name: r.menteeDisplayName,
                photoUrl: r.menteeProfilePictureUrl,
                size: 48,
              ),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.menteeDisplayName, style: theme.textTheme.titleSmall),
                    Text(r.area, style: theme.textTheme.bodyMedium),
                    Text(Format.ago(r.createdAt), style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              if (!r.isPending) Tag(r.statusLabel, tone: _tone(r)),
            ],
          ),
          if ((r.message ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: Gap.md),
            Text(r.message!.trim(), style: theme.textTheme.bodyMedium),
          ],
          if (r.isPending) ...[
            const SizedBox(height: Gap.md),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : () => _decide(accept: true),
                    child: const Text('Accept'),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : () => _decide(accept: false),
                    child: const Text('Decline'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

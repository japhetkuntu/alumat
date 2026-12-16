import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/form_page.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/core/widgets/toast.dart';
import 'package:alumunion_app/features/referrals/data/referrals_repository.dart';
import 'package:alumunion_app/features/referrals/domain/referral_models.dart';
import 'package:alumunion_app/features/referrals/presentation/referrals_providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// Bringing people into the community: the member's own link, an email invitation, how their invitations have gone,
/// and who has brought in the most.
class ReferralsScreen extends ConsumerWidget {
  const ReferralsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(referralInfoProvider);
    Future<void> refresh() async {
      ref
        ..invalidate(referralInfoProvider)
        ..invalidate(myReferralsProvider)
        ..invalidate(referralLeaderboardProvider);
      await ref.read(referralInfoProvider.future);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Referrals')),
      body: RefreshIndicator.adaptive(
        onRefresh: refresh,
        child: switch (info) {
          AsyncValue(:final value?) => ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
            children: [
              Text(
                'Bring in people who belong here. You get ${ReferralPoints.joined} points when someone joins '
                'with your link, and ${ReferralPoints.paidDuesBonus} more once they pay their dues.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: Gap.lg),
              _YourLink(code: value.referralCode),
              const SizedBox(height: Gap.lg),
              _Figures(info: value),
              if (value.hasReferrerBadge) ...[
                const SizedBox(height: Gap.sm),
                Text(
                  'You have earned the Referrer badge.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: Gap.xl),
              const _InviteByEmail(),
              const SizedBox(height: Gap.xl),
              const _YourInvitations(),
              const SizedBox(height: Gap.xl),
              const _TopReferrers(),
            ],
          ),
          AsyncValue(:final error?) => ListView(
            children: [
              ErrorState(error: error, title: "Referrals couldn't load", onRetry: refresh),
            ],
          ),
          _ => const _ReferralsSkeleton(),
        },
      ),
    );
  }
}

/// The link to the community's sign-up page with the member's code, to share however they like.
class _YourLink extends ConsumerWidget {
  const _YourLink({required this.code});

  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final institution = ref.watch(sessionControllerProvider).value?.current?.institution;
    if (institution == null || code.isEmpty) return const SizedBox.shrink();
    final link = ref
        .watch(appConfigProvider)
        .institutionWebUrl(institution.slug, 'register?ref=$code');
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Your link', style: theme.textTheme.labelMedium),
          const SizedBox(height: Gap.xs),
          SelectableText('$link', style: theme.textTheme.bodyMedium),
          const SizedBox(height: Gap.xs),
          Text('Your code: $code', style: theme.textTheme.bodySmall),
          const SizedBox(height: Gap.md),
          Row(
            children: [
              Expanded(
                child: Builder(
                  builder: (context) => FilledButton.icon(
                    onPressed: () {
                      final box = context.findRenderObject() as RenderBox?;
                      SharePlus.instance
                          .share(
                            ShareParams(
                              text: 'Join us on ${institution.name}: $link',
                              subject: 'Join ${institution.name}',
                              sharePositionOrigin: box == null
                                  ? null
                                  : box.localToGlobal(Offset.zero) & box.size,
                            ),
                          )
                          .ignore();
                    },
                    icon: Icon(
                      theme.platform == TargetPlatform.iOS ? Icons.ios_share : Icons.share,
                      size: 18,
                    ),
                    label: const Text('Share link'),
                  ),
                ),
              ),
              const SizedBox(width: Gap.sm),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: '$link'));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(const SnackBar(content: ToastContent('Link copied')));
                    }
                  },
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('Copy'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Points, place, and how many joined or went on to pay dues, two to a row.
class _Figures extends StatelessWidget {
  const _Figures({required this.info});

  final ReferralInfo info;

  @override
  Widget build(BuildContext context) {
    final rank = info.rank;
    final cells = [
      ('Points', '${info.points}'),
      ('Your place', rank == null ? 'Not yet' : Format.ordinal(rank)),
      ('Joined', '${info.registeredReferrals}'),
      ('Paid dues', '${info.membershipPaidReferrals}'),
    ];
    Widget cell((String, String) c) => Semantics(
      container: true,
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(c.$1, style: Theme.of(context).textTheme.labelSmall),
            const SizedBox(height: 6),
            Text(
              c.$2,
              maxLines: 1,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontFeatures: tabularFigures),
            ),
          ],
        ),
      ),
    );
    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var r = 0; r < 2; r++) ...[
            if (r > 0) const Divider(height: 1),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cell(cells[r * 2])),
                  const VerticalDivider(width: 1),
                  Expanded(child: cell(cells[r * 2 + 1])),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InviteByEmail extends ConsumerStatefulWidget {
  const _InviteByEmail();

  @override
  ConsumerState<_InviteByEmail> createState() => _InviteByEmailState();
}

class _InviteByEmailState extends ConsumerState<_InviteByEmail> {
  final _email = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      final message = await ref.read(referralsRepositoryProvider).invite(email);
      ref
        ..invalidate(referralInfoProvider)
        ..invalidate(myReferralsProvider);
      _email.clear();
      FocusManager.instance.primaryFocus?.unfocus();
      messenger.showSnackBar(SnackBar(content: ToastContent(message)));
    } on Object catch (e, stack) {
      if (mounted) setState(() => _error = ApiException.messageFor(e, stack));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionHeader(
        'Invite by email',
        subtitle: 'We send them your link. People already in the community are not emailed.',
      ),
      TextField(
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        textInputAction: TextInputAction.send,
        onSubmitted: (_) => _send(),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        decoration: InputDecoration(labelText: 'Their email address', errorText: _error),
      ),
      const SizedBox(height: Gap.md),
      BusyButton(label: 'Send invitation', busy: _busy, onPressed: _send),
    ],
  );
}

class _YourInvitations extends ConsumerWidget {
  const _YourInvitations();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final mine = ref.watch(myReferralsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          'Your invitations',
          subtitle: switch (mine) {
            AsyncValue(:final value?) when value.isNotEmpty =>
              '${value.length} sent · ${value.where((r) => r.joined).length} joined',
            _ => null,
          },
        ),
        switch (mine) {
          AsyncValue(:final value?) when value.isEmpty => const EmptyNote(
            icon: Icons.person_add_rounded,
            text: 'No one yet. Share your link or send an invitation above, and you can follow each one here.',
          ),
          AsyncValue(:final value?) => PanelList(
            children: [for (final r in value) _InvitationRow(referral: r)],
          ),
          AsyncValue(:final error?) => Text(
            ApiException.messageFor(error),
            style: theme.textTheme.bodySmall,
          ),
          _ => const SkeletonScope(
            child: Column(
              children: [
                Skeleton(),
                SizedBox(height: Gap.sm),
                Skeleton(),
              ],
            ),
          ),
        },
      ],
    );
  }
}

class _InvitationRow extends StatelessWidget {
  const _InvitationRow({required this.referral});

  final Referral referral;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = referral;
    final (label, tone) = r.paidDues
        ? ('Paid dues', TagTone.success)
        : r.joined
        ? ('Joined', TagTone.brand)
        : ('Invited', TagTone.neutral);
    return Semantics(
      container: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.who,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  Text('Invited ${Format.date(r.createdAt)}', style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: Gap.md),
            Tag(label, tone: tone),
          ],
        ),
      ),
    );
  }
}

class _TopReferrers extends ConsumerWidget {
  const _TopReferrers();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final board = ref.watch(referralLeaderboardProvider);
    final me = ref.watch(sessionControllerProvider).value?.current?.member.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Top referrers', subtitle: 'By points, for people who joined'),
        switch (board) {
          AsyncValue(:final value?) when value.isEmpty => const EmptyNote(
            icon: Icons.emoji_events_rounded,
            text: 'No one has brought anyone in yet. The first person to do it tops this list.',
          ),
          AsyncValue(:final value?) => PanelList(
            children: [for (final s in value) _ReferrerRow(standing: s, mine: s.memberId == me)],
          ),
          AsyncValue(:final error?) => Text(
            ApiException.messageFor(error),
            style: theme.textTheme.bodySmall,
          ),
          _ => const SkeletonScope(
            child: Column(
              children: [
                Skeleton(),
                SizedBox(height: Gap.sm),
                Skeleton(),
              ],
            ),
          ),
        },
      ],
    );
  }
}

class _ReferrerRow extends StatelessWidget {
  const _ReferrerRow({required this.standing, required this.mine});

  final ReferrerStanding standing;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = standing;
    final joined = s.totalReferrals == 1 ? '1 joined' : '${s.totalReferrals} joined';
    return Semantics(
      container: true,
      child: Container(
        decoration: mine
            ? BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.05),
                border: Border(left: BorderSide(color: theme.colorScheme.primary, width: 3)),
              )
            : null,
        padding: EdgeInsets.fromLTRB(mine ? Gap.lg - 3 : Gap.lg, Gap.md, Gap.lg, Gap.md),
        child: Row(
          children: [
            SizedBox(
              width: 28,
              child: Text(
                '${s.rank}',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontFeatures: tabularFigures,
                  color: s.rank <= 3 ? theme.colorScheme.primary : AppColors.mutedForeground,
                ),
              ),
            ),
            PersonAvatar(name: s.name, photoUrl: s.profilePictureUrl, size: 36),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: Gap.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(s.name, style: theme.textTheme.titleSmall),
                      if (mine) const Tag('You', tone: TagTone.brand),
                    ],
                  ),
                  Text(
                    '$joined · ${s.membershipPaidReferrals} paid dues',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: Gap.md),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${s.points}',
                  style: theme.textTheme.titleMedium?.copyWith(fontFeatures: tabularFigures),
                ),
                Text('points', style: theme.textTheme.labelSmall),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReferralsSkeleton extends StatelessWidget {
  const _ReferralsSkeleton();

  @override
  Widget build(BuildContext context) => SkeletonScope(
    caption: const LoadingCaption(Loading.invites),
    label: 'Loading referrals',
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.lg),
      children: const [
        Skeleton(),
        SizedBox(height: Gap.xs),
        Skeleton(width: 220),
        SizedBox(height: Gap.lg),
        Skeleton(height: 140),
        SizedBox(height: Gap.lg),
        Skeleton(height: 160),
        SizedBox(height: Gap.xl),
        Skeleton(width: 160, height: 20),
        SizedBox(height: Gap.md),
        Skeleton(height: 48),
      ],
    ),
  );
}

import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/app/routes.dart';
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
import 'package:alumunion_app/features/badges/badge_medal.dart';
import 'package:alumunion_app/features/badges/badges.dart';
import 'package:alumunion_app/features/referrals/data/referrals_repository.dart';
import 'package:alumunion_app/features/referrals/domain/referral_models.dart';
import 'package:alumunion_app/features/referrals/presentation/referrals_providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
              _YourLink(code: value.referralCode),
              const SizedBox(height: Gap.md),
              _Figures(info: value),
              if (value.hasReferrerBadge) ...[const SizedBox(height: Gap.md), const _Badge()],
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

/// The top of the page, in the community's colour: what this is, what it earns, and the member's own
/// link to the sign-up page, ready to share however they like.
class _YourLink extends ConsumerWidget {
  const _YourLink({required this.code});

  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final on = theme.colorScheme.onPrimary;
    final institution = ref.watch(sessionControllerProvider).value?.current?.institution;
    if (institution == null || code.isEmpty) return const SizedBox.shrink();
    final link = ref
        .watch(appConfigProvider)
        .institutionWebUrl(institution.slug, 'register?ref=$code');

    Future<void> copy() async {
      HapticFeedback.selectionClick().ignore();
      final messenger = ScaffoldMessenger.of(context);
      await Clipboard.setData(ClipboardData(text: '$link'));
      messenger.showSnackBar(const SnackBar(content: ToastContent('Link copied')));
    }

    Widget step(IconData icon, String what, String? worth) => Expanded(
      child: Column(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: on.withValues(alpha: 0.16), shape: BoxShape.circle),
            child: Icon(icon, color: on, size: 23),
          ),
          const SizedBox(height: Gap.sm),
          Text(
            what,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelMedium?.copyWith(color: on),
          ),
          if (worth != null) ...[
            const SizedBox(height: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: on, borderRadius: BorderRadius.circular(20)),
              child: Text(
                worth,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: primary, borderRadius: BorderRadius.circular(Corner.sheet)),
      child: Stack(
        children: [
          // Two soft rings out of the corner, like something spreading.
          for (final (size, alpha) in const [(230.0, 0.07), (140.0, 0.08)])
            Positioned(
              top: -size / 2,
              right: -size / 2,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: on.withValues(alpha: alpha),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(Gap.page),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Bring your people in',
                  style: theme.textTheme.headlineSmall?.copyWith(color: on),
                ),
                const SizedBox(height: Gap.xs),
                Text(
                  'You know who is missing from ${institution.name}.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: on.withValues(alpha: 0.85)),
                ),
                const SizedBox(height: Gap.xl),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    step(Icons.send_rounded, 'You share', null),
                    step(
                      Icons.person_add_alt_1_rounded,
                      'They join',
                      '+${ReferralPoints.joined} points',
                    ),
                    step(
                      Icons.verified_rounded,
                      'They pay dues',
                      '+${ReferralPoints.paidDuesBonus} points',
                    ),
                  ],
                ),
                const SizedBox(height: Gap.xl),
                Material(
                  color: on.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(Corner.card),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: copy,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.md, Gap.md),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Your code',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: on.withValues(alpha: 0.75),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    code,
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      color: on,
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$link'.replaceFirst(RegExp('^https?://'), ''),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: on.withValues(alpha: 0.75),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: Gap.sm),
                          Column(
                            children: [
                              Icon(Icons.copy_rounded, color: on, size: 22),
                              const SizedBox(height: 3),
                              Text('Copy', style: theme.textTheme.labelSmall?.copyWith(color: on)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: Gap.md),
                Builder(
                  builder: (context) => FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: on, foregroundColor: primary),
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
                      size: 19,
                    ),
                    label: const Text('Share link'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kind = badgeKind('Referrer');
    return Panel(
      onTap: () => context.push(Routes.badges),
      child: Row(
        children: [
          BadgeMedal(kind, size: 56),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(kind.title, style: theme.textTheme.titleSmall),
                Text('You earned this badge. See all of yours.', style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, size: 20),
        ],
      ),
    );
  }
}

/// Points, place, and how many joined or went on to pay dues, two tiles to a row.
class _Figures extends StatelessWidget {
  const _Figures({required this.info});

  final ReferralInfo info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final rank = info.rank;
    final cells = [
      (Icons.stars_rounded, 'Points', '${info.points}'),
      (Icons.emoji_events_rounded, 'Your place', rank == null ? 'Not yet' : Format.ordinal(rank)),
      (Icons.group_add_rounded, 'Joined', '${info.registeredReferrals}'),
      (Icons.verified_rounded, 'Paid dues', '${info.membershipPaidReferrals}'),
    ];
    Widget cell((IconData, String, String) c) => Expanded(
      child: Semantics(
        container: true,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(Corner.card),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(c.$1, color: primary, size: 21),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        c.$3,
                        maxLines: 1,
                        style: theme.textTheme.titleLarge?.copyWith(
                          height: 1.15,
                          fontFeatures: tabularFigures,
                        ),
                      ),
                    ),
                    Text(
                      c.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Column(
      children: [
        Row(
          children: [
            cell(cells[0]),
            const SizedBox(width: Gap.md),
            cell(cells[1]),
          ],
        ),
        const SizedBox(height: Gap.md),
        Row(
          children: [
            cell(cells[2]),
            const SizedBox(width: Gap.md),
            cell(cells[3]),
          ],
        ),
      ],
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
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: InputDecoration(
                labelText: 'Their email address',
                prefixIcon: const Icon(
                  Icons.mail_outline_rounded,
                  color: AppColors.mutedForeground,
                ),
                filled: true,
                fillColor: AppColors.muted,
                errorText: _error,
                errorMaxLines: 2,
              ),
            ),
            const SizedBox(height: Gap.md),
            BusyButton(label: 'Send invitation', busy: _busy, onPressed: _send),
          ],
        ),
      ),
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
            PersonAvatar(name: r.who, size: 40),
            const SizedBox(width: Gap.md),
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
        color: mine ? theme.colorScheme.primary.withValues(alpha: 0.07) : null,
        padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: switch (s.rank) {
                  1 => const Color(0xFFF2C14E),
                  2 => const Color(0xFFC9CED6),
                  3 => const Color(0xFFDDA77B),
                  _ => AppColors.muted,
                },
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${s.rank}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: tabularFigures,
                  ),
                ),
              ),
            ),
            const SizedBox(width: Gap.sm),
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
        Skeleton(height: 380),
        SizedBox(height: Gap.md),
        Skeleton(height: 66),
        SizedBox(height: Gap.md),
        Skeleton(height: 66),
        SizedBox(height: Gap.xl),
        Skeleton(width: 160, height: 20),
        SizedBox(height: Gap.md),
        Skeleton(height: 48),
      ],
    ),
  );
}

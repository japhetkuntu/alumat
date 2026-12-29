import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/member_id.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/core/widgets/skeleton.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:alumunion_app/core/widgets/tag.dart';
import 'package:alumunion_app/features/badges/badge_medal.dart';
import 'package:alumunion_app/features/badges/badges.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The member's own profile, and what the directory shows of it.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider);
    Future<void> refresh() async {
      ref.invalidate(myProfileProvider);
      await ref.read(myProfileProvider.future);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Your profile'),
        actions: [
          if (profile.hasValue)
            TextButton(
              onPressed: () => context.push(Routes.editProfile),
              child: const Text('Edit'),
            ),
          const SizedBox(width: Gap.sm),
        ],
      ),
      body: RefreshIndicator.adaptive(
        onRefresh: refresh,
        child: switch (profile) {
          AsyncValue(:final value?) => _ProfileView(profile: value),
          AsyncValue(:final error?) => ListView(
            children: [
              ErrorState(error: error, onRetry: refresh, title: "Your profile couldn't load"),
            ],
          ),
          _ => ListView(
            padding: const EdgeInsets.all(Gap.page),
            physics: const NeverScrollableScrollPhysics(),
            children: const [
              SkeletonScope(
                label: 'Loading your profile',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Skeleton(width: 88, height: 88),
                    SizedBox(height: Gap.lg),
                    Skeleton(width: 200, height: 24),
                    SizedBox(height: Gap.sm),
                    Skeleton(width: 140),
                    SizedBox(height: Gap.xl),
                    PanelList(children: [SkeletonRow(leadingSize: 0), SkeletonRow(leadingSize: 0)]),
                  ],
                ),
              ),
            ],
          ),
        },
      ),
    );
  }
}

class _ProfileView extends ConsumerWidget {
  const _ProfileView({required this.profile});

  final MemberProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(communitySettingsProvider).orDefault;
    final role = [
      if ((profile.jobTitle ?? '').isNotEmpty) profile.jobTitle!,
      if ((profile.company ?? '').isNotEmpty) profile.company!,
    ].join(' at ');
    String orDash(String? v) => (v ?? '').trim().isEmpty ? 'Not added' : v!.trim();

    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: PersonAvatar(
            name: profile.fullName,
            photoUrl: profile.profilePictureUrl,
            size: 88,
          ),
        ),
        const SizedBox(height: Gap.lg),
        Text(profile.fullName, style: theme.textTheme.headlineSmall),
        if (role.isNotEmpty) ...[
          const SizedBox(height: Gap.xs),
          Text(role, style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.mutedForeground)),
        ],
        const SizedBox(height: Gap.md),
        Wrap(
          spacing: Gap.sm,
          runSpacing: Gap.sm,
          children: [
            if (settings.has(Feature.contributions) && profile.isMembershipActive)
              const Tag('Membership active', tone: TagTone.success)
            else if (settings.has(Feature.contributions))
              const Tag('Membership not active', tone: TagTone.warning),
            if (settings.hasGraduationYears && (profile.graduationYear ?? 0) > 0)
              Tag(settings.yearLabel(profile.graduationYear!)),
          ],
        ),
        if ((profile.memberNumber ?? '').isNotEmpty) ...[
          const SizedBox(height: Gap.md),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Member number', style: theme.textTheme.labelSmall),
                const SizedBox(height: Gap.xs),
                MemberIdText(
                  profile.memberNumber!,
                  style: theme.textTheme.titleMedium!.copyWith(fontFeatures: tabularFigures),
                ),
              ],
            ),
          ),
        ],
        if (ref.watch(membershipStatusProvider).value?.isLifetime ?? false) ...[
          const SizedBox(height: Gap.sm),
          Text('Dues paid for life', style: theme.textTheme.bodySmall),
        ] else if (profile.isMembershipActive && profile.membershipExpiry != null) ...[
          const SizedBox(height: Gap.sm),
          Text(
            'Paid up until ${Format.date(profile.membershipExpiry!)}',
            style: theme.textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: Gap.xl),
        const _Badges(),
        const SectionHeader('Details'),
        PanelList(
          children: [
            _Field('Email', profile.email, shown: profile.showEmailOnDirectory),
            _Field('Phone', orDash(profile.phone), shown: profile.showPhoneOnDirectory),
            _Field('Work', orDash(role), shown: profile.showCompanyOnDirectory),
            _Field('Location', orDash(profile.location), shown: true),
            _Field('LinkedIn', orDash(profile.linkedInUrl), shown: true),
          ],
        ),
        const SizedBox(height: Gap.xl),
        SectionHeader(
          'About',
          subtitle: profile.showBioOnDirectory ? 'Shown in the directory' : 'Only you see this',
        ),
        Panel(
          child: Text(
            orDash(profile.bio),
            style: (profile.bio ?? '').trim().isEmpty
                ? theme.textTheme.bodyMedium?.copyWith(color: AppColors.mutedForeground)
                : theme.textTheme.bodyMedium,
          ),
        ),
        const SizedBox(height: Gap.lg),
        Text(
          profile.allowIntroductions
              ? 'Members can ask to be introduced to you.'
              : 'Members cannot ask to be introduced to you.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// The member's medals in a row, opening all of them.
class _Badges extends ConsumerWidget {
  const _Badges();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = ref.watch(myBadgesProvider).value;
    if (mine == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final shown = mine.isEmpty
        ? badgeKinds.take(3).toList()
        : [for (final b in mine.take(4)) badgeKind(b.type)];
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.xl),
      child: Panel(
        onTap: () => context.push(Routes.badges),
        child: Row(
          children: [
            for (final k in shown)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: BadgeMedal(k, size: 46, locked: mine.isEmpty),
              ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Text(
                mine.isEmpty
                    ? 'Earn your first badge'
                    : mine.length == 1
                    ? '1 badge'
                    : '${mine.length} badges',
                style: theme.textTheme.titleSmall,
              ),
            ),
            const Icon(Icons.chevron_right, size: 20),
          ],
        ),
      ),
    );
  }
}

/// One line of the profile, with whether the directory shows it.
class _Field extends StatelessWidget {
  const _Field(this.label, this.value, {required this.shown});

  final String label;
  final String value;
  final bool shown;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final missing = value == 'Not added';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 84, child: Text(label, style: theme.textTheme.bodySmall)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: missing ? AppColors.mutedForeground : null,
                  ),
                ),
                if (!missing && !shown) ...[
                  const SizedBox(height: 2),
                  Text('Hidden from the directory', style: theme.textTheme.labelSmall),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

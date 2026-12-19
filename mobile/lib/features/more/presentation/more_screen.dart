import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
import 'package:alumunion_app/core/widgets/confirm.dart';
import 'package:alumunion_app/core/widgets/feature_tile.dart';
import 'package:alumunion_app/core/widgets/institution_mark.dart';
import 'package:alumunion_app/core/widgets/panel.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_bell.dart';
import 'package:alumunion_app/features/notifications/presentation/notifications_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(sessionControllerProvider).value;
    final current = state?.current;
    if (state == null || current == null) return const SizedBox.shrink();
    final sessions = ref.read(sessionControllerProvider.notifier);
    final settings = ref.watch(communitySettingsProvider).orDefault;
    final profile = ref.watch(myProfileProvider).value;
    final unread = ref.watch(unreadNotificationsProvider).value ?? 0;
    final theme = Theme.of(context);
    final name =
        profile?.fullName ?? '${current.member.firstName} ${current.member.lastName}'.trim();

    Widget tile(IconData icon, String title, String route) =>
        FeatureTile(icon: icon, label: title, onTap: () => context.push(route));
    // In groups, so twenty destinations can be scanned instead of read one by one.
    final community = [
      if (settings.has(Feature.directory))
        tile(Icons.people_alt_rounded, 'Directory', Routes.directory),
      if (settings.has(Feature.communities))
        tile(Icons.groups_rounded, 'Groups', Routes.communities),
      if (settings.has(Feature.forum)) tile(Icons.forum_rounded, 'Forum', Routes.forum),
      if (settings.has(Feature.news)) tile(Icons.article_rounded, 'News', Routes.news),
      if (settings.has(Feature.photoAlbums))
        tile(Icons.photo_library_rounded, 'Photo albums', Routes.albums),
      if (settings.has(Feature.spotlights))
        tile(Icons.star_rounded, 'Spotlights', Routes.spotlights),
      if (settings.has(Feature.alumniMap))
        tile(Icons.public_rounded, 'Community map', Routes.alumniMap),
    ];
    final grow = [
      if (settings.has(Feature.jobs)) tile(Icons.work_rounded, 'Jobs', Routes.jobs),
      if (settings.has(Feature.mentorship))
        tile(Icons.school_rounded, 'Mentorship', Routes.mentorship),
      if (settings.has(Feature.businessDirectory))
        tile(Icons.store_mall_directory_rounded, 'Businesses', Routes.businesses),
      if (settings.has(Feature.resources))
        tile(Icons.folder_rounded, 'Resources', Routes.resources),
      if (settings.has(Feature.referrals))
        tile(Icons.person_add_rounded, 'Referrals', Routes.referrals),
      // Year groups are what it ranks: a community without years has nothing to show there.
      if (settings.has(Feature.leaderboard) && settings.hasGraduationYears)
        tile(Icons.leaderboard_rounded, 'Leaderboard', Routes.leaderboard),
    ];
    final doing = [
      // It shows events and payment deadlines: with neither switched on it has nothing.
      if (settings.has(Feature.calendar) &&
          (settings.has(Feature.events) || settings.has(Feature.contributions)))
        tile(Icons.calendar_month_rounded, 'Calendar', Routes.calendar),
      if (settings.has(Feature.polls))
        tile(Icons.how_to_vote_rounded, 'Polls and elections', Routes.polls),
      if (settings.has(Feature.store)) tile(Icons.storefront_rounded, 'Shop', Routes.store),
      if (settings.has(Feature.services))
        tile(Icons.description_rounded, 'Services', Routes.services),
    ];
    final yours = [
      tile(Icons.qr_code_2_rounded, 'Member card', Routes.memberCard),
      if (settings.has(Feature.contributions))
        tile(Icons.workspace_premium_rounded, 'Membership certificate', Routes.certificate),
      tile(Icons.military_tech_rounded, 'Badges', Routes.badges),
    ];
    final groups = [
      ('Get things done', doing),
      ('Your membership', yours),
      ('Community', community),
      ('Grow', grow),
    ];

    Widget row(IconData icon, String title, String route, {Widget? trailing}) => ListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: trailing ?? const Icon(Icons.chevron_right, size: 20),
      onTap: () => context.push(route),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      // Built whole, not lazily: it is short, and every destination should be there to find.
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Panel(
              onTap: () => context.push(Routes.profile),
              child: Row(
                children: [
                  PersonAvatar(name: name, photoUrl: profile?.profilePictureUrl, size: 52),
                  const SizedBox(width: Gap.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 2),
                        Text('View and edit your profile', style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 20),
                ],
              ),
            ),
            const SizedBox(height: Gap.xl),
            for (final (title, tiles) in groups)
              if (tiles.isNotEmpty) ...[
                SectionHeader(title),
                Panel(
                  padding: const EdgeInsets.fromLTRB(Gap.sm, Gap.lg, Gap.sm, Gap.sm),
                  child: LayoutBuilder(
                    builder: (context, box) => Wrap(
                      runSpacing: Gap.md,
                      children: [
                        for (final t in tiles)
                          SizedBox(
                            // Large text needs wider cells, or labels break mid-word.
                            width:
                                (box.maxWidth /
                                        (MediaQuery.textScalerOf(context).scale(10) > 13 ? 2 : 4))
                                    .floorToDouble(),
                            child: t,
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: Gap.xl),
              ],
            PanelList(
              children: [
                row(
                  Icons.notifications_none,
                  'Notifications',
                  Routes.notifications,
                  trailing: unread > 0 ? UnreadCount(unread) : null,
                ),
                row(Icons.settings_outlined, 'Settings', Routes.settings),
              ],
            ),
            const SizedBox(height: Gap.xl),
            const SectionHeader('Your communities'),
            PanelList(
              children: [
                ListTile(
                  leading: InstitutionMark(institution: current.institution, size: 32),
                  title: Text(current.institution.name),
                  subtitle: Text(current.member.email),
                  trailing: Text('Current', style: theme.textTheme.labelSmall),
                ),
                for (final other in state.others)
                  ListTile(
                    leading: InstitutionMark(institution: other.institution, size: 32),
                    title: Text(other.institution.name),
                    trailing: const Text('Switch'),
                    onTap: () async {
                      await sessions.switchTo(other.institution.id);
                      if (context.mounted) context.go(Routes.home);
                    },
                  ),
                ListTile(
                  leading: const SizedBox.square(dimension: 32, child: Icon(Icons.add)),
                  title: const Text('Add another community'),
                  subtitle: const Text('Sign in with an email code'),
                  onTap: () => context.push(Routes.email),
                ),
              ],
            ),
            const SizedBox(height: Gap.xl),
            PanelList(
              children: [
                ListTile(
                  leading: const Icon(Icons.logout, color: AppColors.destructive),
                  title: Text(
                    'Sign out of ${current.institution.name}',
                    style: const TextStyle(color: AppColors.destructive),
                  ),
                  onTap: () =>
                      _confirmSignOut(context, current.institution.name, sessions.signOutCurrent),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmSignOut(
    BuildContext context,
    String name,
    Future<void> Function() signOut,
  ) async {
    final ok = await askToConfirm(
      context,
      icon: Icons.logout_rounded,
      title: 'Sign out of $name?',
      message: 'Your other communities stay signed in.',
      confirm: 'Sign out',
    );
    if (ok) await signOut();
  }
}

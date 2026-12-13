import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/theme/app_theme.dart';
import 'package:alumunion_app/core/widgets/avatar.dart';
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

    Widget row(IconData icon, String title, String route, {Widget? trailing}) => ListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: trailing ?? const Icon(Icons.chevron_right, size: 20),
      onTap: () => context.push(route),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xxl),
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
          PanelList(
            children: [
              row(
                Icons.notifications_none,
                'Notifications',
                Routes.notifications,
                trailing: unread > 0 ? UnreadCount(unread) : null,
              ),
              // It shows events and payment deadlines: with neither switched on it has nothing.
              if (settings.has(Feature.calendar) &&
                  (settings.has(Feature.events) || settings.has(Feature.contributions)))
                row(Icons.calendar_month_outlined, 'Calendar', Routes.calendar),
              if (settings.has(Feature.contributions))
                row(Icons.workspace_premium_outlined, 'Membership certificate', Routes.certificate),
              if (settings.has(Feature.directory))
                row(Icons.people_outline, 'Directory', Routes.directory),
              if (settings.has(Feature.communities))
                row(Icons.groups_outlined, 'Groups', Routes.communities),
              if (settings.has(Feature.forum)) row(Icons.forum_outlined, 'Forum', Routes.forum),
              if (settings.has(Feature.mentorship))
                row(Icons.school_outlined, 'Mentorship', Routes.mentorship),
              if (settings.has(Feature.polls))
                row(Icons.how_to_vote_outlined, 'Polls and elections', Routes.polls),
              if (settings.has(Feature.resources))
                row(Icons.folder_open_outlined, 'Resources', Routes.resources),
              // Year groups are what it ranks: a community without years has nothing to show there.
              if (settings.has(Feature.leaderboard) && settings.hasGraduationYears)
                row(Icons.leaderboard_outlined, 'Leaderboard', Routes.leaderboard),
              if (settings.has(Feature.referrals))
                row(Icons.person_add_alt, 'Referrals', Routes.referrals),
              if (settings.has(Feature.spotlights))
                row(Icons.star_outline, 'Spotlights', Routes.spotlights),
              if (settings.has(Feature.photoAlbums))
                row(Icons.photo_library_outlined, 'Photo albums', Routes.albums),
              if (settings.has(Feature.services))
                row(Icons.description_outlined, 'Services', Routes.services),
              if (settings.has(Feature.store)) row(Icons.storefront_outlined, 'Shop', Routes.store),
              if (settings.has(Feature.jobs)) row(Icons.work_outline, 'Jobs', Routes.jobs),
              if (settings.has(Feature.businessDirectory))
                row(Icons.store_mall_directory_outlined, 'Businesses', Routes.businesses),
              if (settings.has(Feature.news)) row(Icons.article_outlined, 'News', Routes.news),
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
    );
  }

  Future<void> _confirmSignOut(
    BuildContext context,
    String name,
    Future<void> Function() signOut,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Sign out of $name?'),
        content: const Text('Your other communities stay signed in.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sign out')),
        ],
      ),
    );
    if (ok ?? false) await signOut();
  }
}

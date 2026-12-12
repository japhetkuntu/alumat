import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/features/auth/presentation/accounts_screen.dart';
import 'package:alumunion_app/features/auth/presentation/code_screen.dart';
import 'package:alumunion_app/features/auth/presentation/email_screen.dart';
import 'package:alumunion_app/features/auth/presentation/password_screen.dart';
import 'package:alumunion_app/features/auth/presentation/pending_screen.dart';
import 'package:alumunion_app/features/auth/presentation/welcome_screen.dart';
import 'package:alumunion_app/features/directory/domain/directory_models.dart';
import 'package:alumunion_app/features/directory/presentation/directory_screen.dart';
import 'package:alumunion_app/features/directory/presentation/member_screen.dart';
import 'package:alumunion_app/features/events/presentation/event_detail_screen.dart';
import 'package:alumunion_app/features/events/presentation/events_screen.dart';
import 'package:alumunion_app/features/give/presentation/campaign_screen.dart';
import 'package:alumunion_app/features/give/presentation/give_screen.dart';
import 'package:alumunion_app/features/home/presentation/home_screen.dart';
import 'package:alumunion_app/features/more/presentation/more_screen.dart';
import 'package:alumunion_app/features/news/presentation/news_post_screen.dart';
import 'package:alumunion_app/features/news/presentation/news_screen.dart';
import 'package:alumunion_app/features/notifications/presentation/notifications_screen.dart';
import 'package:alumunion_app/features/profile/presentation/certificate_screen.dart';
import 'package:alumunion_app/features/profile/presentation/edit_profile_screen.dart';
import 'package:alumunion_app/features/profile/presentation/notification_settings_screen.dart';
import 'package:alumunion_app/features/profile/presentation/profile_screen.dart';
import 'package:alumunion_app/features/profile/presentation/settings_screens.dart';
import 'package:alumunion_app/features/shell/presentation/app_shell.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'router.g.dart';

@Riverpod(keepAlive: true)
GoRouter router(Ref ref) {
  // Re-run the redirect whenever someone signs in, out, or switches account.
  final signedIn = ValueNotifier<bool?>(null);
  ref
    ..listen(
      sessionControllerProvider.select((s) => s.value?.currentInstitutionId),
      (_, id) => signedIn.value = id != null,
      fireImmediately: true,
    )
    ..onDispose(signedIn.dispose);

  return GoRouter(
    initialLocation: Routes.home,
    refreshListenable: signedIn,
    redirect: (context, state) {
      final session = ref.read(sessionControllerProvider);
      if (session.isLoading) return null; // the splash shows until storage is read
      final isSignedIn = session.value?.isSignedIn ?? false;
      final path = state.matchedLocation;
      if (!isSignedIn && !Routes.isPublic(path)) return Routes.welcome;
      if (isSignedIn && path == Routes.welcome) return Routes.home;
      return null;
    },
    routes: [
      GoRoute(path: Routes.welcome, builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: Routes.email, builder: (_, _) => const EmailScreen()),
      GoRoute(path: Routes.code, builder: (_, _) => const CodeScreen()),
      GoRoute(path: Routes.accounts, builder: (_, _) => const AccountsScreen()),
      GoRoute(
        path: Routes.password,
        builder: (_, state) => PasswordScreen(institution: state.extra! as InstitutionSummary),
      ),
      GoRoute(
        path: Routes.pending,
        builder: (_, state) => PendingScreen(institution: state.extra! as InstitutionSummary),
      ),
      GoRoute(
        path: Routes.eventDetail,
        builder: (_, state) => EventDetailScreen(eventId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: Routes.campaignDetail,
        builder: (_, state) => CampaignScreen(campaignId: state.pathParameters['id']!),
      ),
      GoRoute(path: Routes.news, builder: (_, _) => const NewsScreen()),
      GoRoute(path: Routes.notifications, builder: (_, _) => const NotificationsScreen()),
      GoRoute(path: Routes.profile, builder: (_, _) => const ProfileScreen()),
      GoRoute(path: Routes.editProfile, builder: (_, _) => const EditProfileScreen()),
      GoRoute(path: Routes.settings, builder: (_, _) => const SettingsScreen()),
      GoRoute(
        path: Routes.notificationSettings,
        builder: (_, _) => const NotificationSettingsScreen(),
      ),
      GoRoute(path: Routes.changePassword, builder: (_, _) => const ChangePasswordScreen()),
      GoRoute(path: Routes.deleteAccount, builder: (_, _) => const DeleteAccountScreen()),
      GoRoute(path: Routes.certificate, builder: (_, _) => const CertificateScreen()),
      GoRoute(
        path: Routes.newsPostDetail,
        builder: (_, state) => NewsPostScreen(postId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: Routes.member,
        builder: (_, state) => MemberScreen(member: state.extra! as DirectoryMember),
      ),
      // The branches never change; AppShell shows only the tabs this community has switched on.
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell),
        branches: [
          _tab(Routes.home, (_) => const HomeScreen()),
          _tab(Routes.give, (_) => const GiveScreen()),
          _tab(Routes.events, (_) => const EventsScreen()),
          _tab(
            Routes.directory,
            (state) => DirectoryScreen(initialQuery: state.uri.queryParameters['q']),
          ),
          _tab(Routes.more, (_) => const MoreScreen()),
        ],
      ),
    ],
  );
}

StatefulShellBranch _tab(String path, Widget Function(GoRouterState) screen) => StatefulShellBranch(
  routes: [GoRoute(path: path, builder: (_, state) => screen(state))],
);

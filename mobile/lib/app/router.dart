import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/features/albums/presentation/album_screen.dart';
import 'package:alumunion_app/features/albums/presentation/albums_screen.dart';
import 'package:alumunion_app/features/alumni_map/presentation/alumni_map_join_screen.dart';
import 'package:alumunion_app/features/alumni_map/presentation/alumni_map_screen.dart';
import 'package:alumunion_app/features/auth/presentation/accounts_screen.dart';
import 'package:alumunion_app/features/auth/presentation/code_screen.dart';
import 'package:alumunion_app/features/auth/presentation/email_screen.dart';
import 'package:alumunion_app/features/auth/presentation/password_screen.dart';
import 'package:alumunion_app/features/auth/presentation/pending_screen.dart';
import 'package:alumunion_app/features/auth/presentation/welcome_screen.dart';
import 'package:alumunion_app/features/badges/badges_screen.dart';
import 'package:alumunion_app/features/blocks/presentation/blocks.dart';
import 'package:alumunion_app/features/businesses/domain/business_models.dart';
import 'package:alumunion_app/features/businesses/presentation/business_form_screen.dart';
import 'package:alumunion_app/features/businesses/presentation/business_screen.dart';
import 'package:alumunion_app/features/businesses/presentation/businesses_screen.dart';
import 'package:alumunion_app/features/businesses/presentation/my_business_screen.dart';
import 'package:alumunion_app/features/calendar/presentation/calendar_screen.dart';
import 'package:alumunion_app/features/communities/presentation/communities_screen.dart';
import 'package:alumunion_app/features/communities/presentation/community_screen.dart';
import 'package:alumunion_app/features/directory/domain/directory_models.dart';
import 'package:alumunion_app/features/directory/presentation/directory_screen.dart';
import 'package:alumunion_app/features/directory/presentation/member_screen.dart';
import 'package:alumunion_app/features/events/presentation/event_detail_screen.dart';
import 'package:alumunion_app/features/events/presentation/events_screen.dart';
import 'package:alumunion_app/features/forum/presentation/forum_screen.dart';
import 'package:alumunion_app/features/forum/presentation/new_thread_screen.dart';
import 'package:alumunion_app/features/forum/presentation/thread_screen.dart';
import 'package:alumunion_app/features/give/presentation/campaign_screen.dart';
import 'package:alumunion_app/features/give/presentation/give_screen.dart';
import 'package:alumunion_app/features/give/presentation/giving_story_screen.dart';
import 'package:alumunion_app/features/home/presentation/home_screen.dart';
import 'package:alumunion_app/features/introductions/presentation/connections_screen.dart';
import 'package:alumunion_app/features/introductions/presentation/conversation_screen.dart';
import 'package:alumunion_app/features/jobs/presentation/job_screen.dart';
import 'package:alumunion_app/features/jobs/presentation/jobs_screen.dart';
import 'package:alumunion_app/features/jobs/presentation/suggest_job_screen.dart';
import 'package:alumunion_app/features/join/domain/join_models.dart';
import 'package:alumunion_app/features/join/join_links.dart';
import 'package:alumunion_app/features/join/presentation/find_community_screen.dart';
import 'package:alumunion_app/features/join/presentation/join_screen.dart';
import 'package:alumunion_app/features/join/presentation/reset_password_screen.dart';
import 'package:alumunion_app/features/leaderboard/presentation/leaderboard_screen.dart';
import 'package:alumunion_app/features/member_card/member_card_screen.dart';
import 'package:alumunion_app/features/mentorship/presentation/mentor_apply_screen.dart';
import 'package:alumunion_app/features/mentorship/presentation/mentorship_screen.dart';
import 'package:alumunion_app/features/more/presentation/more_screen.dart';
import 'package:alumunion_app/features/news/presentation/news_post_screen.dart';
import 'package:alumunion_app/features/news/presentation/news_screen.dart';
import 'package:alumunion_app/features/notifications/presentation/notifications_screen.dart';
import 'package:alumunion_app/features/polls/presentation/poll_screen.dart';
import 'package:alumunion_app/features/polls/presentation/polls_screen.dart';
import 'package:alumunion_app/features/profile/presentation/certificate_screen.dart';
import 'package:alumunion_app/features/profile/presentation/edit_profile_screen.dart';
import 'package:alumunion_app/features/profile/presentation/notification_settings_screen.dart';
import 'package:alumunion_app/features/profile/presentation/profile_screen.dart';
import 'package:alumunion_app/features/profile/presentation/settings_screens.dart';
import 'package:alumunion_app/features/referrals/presentation/referrals_screen.dart';
import 'package:alumunion_app/features/resources/presentation/resource_screen.dart';
import 'package:alumunion_app/features/resources/presentation/resources_screen.dart';
import 'package:alumunion_app/features/services/presentation/requests_screen.dart';
import 'package:alumunion_app/features/services/presentation/service_screen.dart';
import 'package:alumunion_app/features/services/presentation/services_screen.dart';
import 'package:alumunion_app/features/shell/presentation/app_frame.dart';
import 'package:alumunion_app/features/shell/presentation/tab_fade.dart';
import 'package:alumunion_app/features/spotlights/presentation/share_story_screen.dart';
import 'package:alumunion_app/features/spotlights/presentation/spotlight_screen.dart';
import 'package:alumunion_app/features/spotlights/presentation/spotlights_screen.dart';
import 'package:alumunion_app/features/store/presentation/cart_screen.dart';
import 'package:alumunion_app/features/store/presentation/orders_screen.dart';
import 'package:alumunion_app/features/store/presentation/product_screen.dart';
import 'package:alumunion_app/features/store/presentation/store_screen.dart';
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
      // An institution's web link that opened the app (`https://{slug}.{domain}/register?…`).
      if (state.uri.hasAuthority) {
        final location = appLocationForLink(state.uri, ref.read(appConfigProvider));
        if (location != null) return location;
      }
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
      GoRoute(path: Routes.find, builder: (_, _) => const FindCommunityScreen()),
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
        path: Routes.join,
        builder: (_, state) {
          final q = state.uri.queryParameters;
          return JoinScreen(
            link: SignUpLink(
              slug: state.pathParameters['slug']!,
              referralCode: q['ref'],
              communityId: q['community'],
              channel: q['src'],
              onboardingToken: q['ob'],
            ),
          );
        },
      ),
      GoRoute(
        path: Routes.resetPassword,
        builder: (_, state) => ResetPasswordScreen(
          slug: state.pathParameters['slug']!,
          email: state.uri.queryParameters['email'] ?? '',
          token: state.uri.queryParameters['token'] ?? '',
        ),
      ),
      // Everything below is for signed-in members, inside one frame that keeps the tab bar on
      // screen: a page opened from any tab never hides it, so no one has to back out to reach it.
      // Full-screen things (the gallery, the link viewer, checkout) open above it on the root
      // navigator instead.
      ShellRoute(
        builder: (_, state, child) => AppFrame(location: state.uri.path, child: child),
        routes: [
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
          GoRoute(path: Routes.blockedMembers, builder: (_, _) => const BlockedMembersScreen()),
          GoRoute(path: Routes.certificate, builder: (_, _) => const CertificateScreen()),
          GoRoute(path: Routes.memberCard, builder: (_, _) => const MemberCardScreen()),
          GoRoute(path: Routes.badges, builder: (_, _) => const BadgesScreen()),
          GoRoute(path: Routes.givingStory, builder: (_, _) => const GivingStoryScreen()),
          GoRoute(path: Routes.forum, builder: (_, _) => const ForumScreen()),
          GoRoute(
            path: Routes.forumNew,
            builder: (_, state) => NewThreadScreen(
              categoryId: state.extra as String?,
              communityId: state.uri.queryParameters['community'],
            ),
          ),
          GoRoute(
            path: Routes.forumThreadDetail,
            builder: (_, state) => ThreadScreen(threadId: state.pathParameters['id']!),
          ),
          GoRoute(path: Routes.communities, builder: (_, _) => const CommunitiesScreen()),
          GoRoute(
            path: Routes.communityDetail,
            builder: (_, state) => CommunityScreen(communityId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: Routes.conversationDetail,
            builder: (_, state) => ConversationScreen(id: state.pathParameters['id']!),
          ),
          GoRoute(path: Routes.mentorship, builder: (_, _) => const MentorshipScreen()),
          GoRoute(path: Routes.polls, builder: (_, _) => const PollsScreen()),
          GoRoute(
            path: Routes.pollDetail,
            builder: (_, state) => PollScreen(id: state.pathParameters['id']!),
          ),
          GoRoute(path: Routes.resources, builder: (_, _) => const ResourcesScreen()),
          GoRoute(
            path: Routes.resourceDetail,
            builder: (_, state) => ResourceScreen(resourceId: state.pathParameters['id']!),
          ),
          GoRoute(path: Routes.albums, builder: (_, _) => const AlbumsScreen()),
          GoRoute(path: Routes.alumniMap, builder: (_, _) => const AlumniMapScreen()),
          GoRoute(path: Routes.alumniMapJoin, builder: (_, _) => const AlumniMapJoinScreen()),
          GoRoute(path: Routes.leaderboard, builder: (_, _) => const LeaderboardScreen()),
          GoRoute(path: Routes.calendar, builder: (_, _) => const CalendarScreen()),
          GoRoute(path: Routes.services, builder: (_, _) => const ServicesScreen()),
          GoRoute(path: Routes.serviceRequests, builder: (_, _) => const RequestsScreen()),
          GoRoute(
            path: Routes.serviceDetail,
            builder: (_, state) => ServiceScreen(serviceId: state.pathParameters['id']!),
          ),
          GoRoute(path: Routes.businesses, builder: (_, _) => const BusinessesScreen()),
          GoRoute(path: Routes.myBusiness, builder: (_, _) => const MyBusinessScreen()),
          GoRoute(
            path: Routes.businessForm,
            builder: (_, state) => BusinessFormScreen(existing: state.extra as BusinessListing?),
          ),
          GoRoute(
            path: Routes.businessDetail,
            builder: (_, state) => BusinessScreen(businessId: state.pathParameters['id']!),
          ),
          GoRoute(path: Routes.store, builder: (_, _) => const StoreScreen()),
          GoRoute(path: Routes.storeCart, builder: (_, _) => const CartScreen()),
          GoRoute(path: Routes.storeOrders, builder: (_, _) => const OrdersScreen()),
          GoRoute(
            path: Routes.storeProductDetail,
            builder: (_, state) => ProductScreen(productId: state.pathParameters['id']!),
          ),
          GoRoute(path: Routes.referrals, builder: (_, _) => const ReferralsScreen()),
          GoRoute(
            path: Routes.spotlights,
            builder: (_, state) =>
                SpotlightsScreen(yours: state.uri.queryParameters['tab'] == 'yours'),
          ),
          GoRoute(path: Routes.spotlightShare, builder: (_, _) => const ShareStoryScreen()),
          GoRoute(
            path: Routes.spotlightDetail,
            builder: (_, state) => SpotlightScreen(spotlightId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: Routes.albumDetail,
            builder: (_, state) => AlbumScreen(albumId: state.pathParameters['id']!),
          ),
          GoRoute(path: Routes.mentorApply, builder: (_, _) => const MentorApplyScreen()),
          GoRoute(path: Routes.jobs, builder: (_, _) => const JobsScreen()),
          GoRoute(path: Routes.jobsSuggest, builder: (_, _) => const SuggestJobScreen()),
          GoRoute(
            path: Routes.jobDetail,
            builder: (_, state) => JobScreen(jobId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: Routes.newsPostDetail,
            builder: (_, state) => NewsPostScreen(postId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: Routes.directory,
            builder: (_, state) => DirectoryScreen(initialQuery: state.uri.queryParameters['q']),
          ),
          GoRoute(
            path: Routes.member,
            builder: (_, state) => MemberScreen(member: state.extra! as DirectoryMember),
          ),
          // The branches never change; AppShell shows only the tabs this community has switched on.
          StatefulShellRoute(
            builder: (_, _, shell) => shell,
            navigatorContainerBuilder: (_, shell, children) =>
                TabFade(index: shell.currentIndex, children: children),
            branches: [
              _tab(Routes.home, (_) => const HomeScreen()),
              _tab(Routes.give, (_) => const GiveScreen()),
              _tab(
                Routes.connections,
                (state) =>
                    ConnectionsScreen(requests: state.uri.queryParameters['tab'] == 'requests'),
              ),
              _tab(Routes.events, (_) => const EventsScreen()),
              _tab(Routes.more, (_) => const MoreScreen()),
            ],
          ),
        ],
      ),
    ],
  );
}

StatefulShellBranch _tab(String path, Widget Function(GoRouterState) screen) => StatefulShellBranch(
  routes: [
    GoRoute(
      path: path,
      builder: (_, state) =>
          path == Routes.home ? screen(state) : _BackToHome(child: screen(state)),
    ),
  ],
);

/// On Android, Back from a tab goes to Home, and only Back from Home leaves the app.
class _BackToHome extends StatelessWidget {
  const _BackToHome({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) context.go(Routes.home);
    },
    child: child,
  );
}

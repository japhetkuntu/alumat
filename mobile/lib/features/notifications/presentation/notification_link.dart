import 'package:alumunion_app/app/routes.dart';

/// Where in the app a notification's link leads. Notifications carry web portal links (absolute
/// or a bare path); the ones the app has a screen for open there, the rest return null.
String? appRouteFor(String? actionUrl) {
  if (actionUrl == null || actionUrl.trim().isEmpty) return null;
  final uri = Uri.tryParse(actionUrl.trim());
  if (uri == null) return null;
  final parts = uri.pathSegments.where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return Routes.home;
  final id = parts.length > 1 ? parts[1] : null;
  return switch (parts.first) {
    'dashboard' => Routes.home,
    'notifications' => Routes.notifications,
    'events' => id == null ? Routes.events : Routes.event(id),
    'contributions' => id == null ? Routes.give : Routes.campaign(id),
    'campaigns' ||
    'give' ||
    'fundraiser' ||
    'payment-campaign' => id == null ? Routes.give : Routes.campaign(id),
    'news' => id == null ? Routes.news : Routes.newsPost(id),
    'forum' => id == null ? Routes.forum : Routes.forumThread(id),
    'jobs' => id == null ? Routes.jobs : Routes.job(id),
    'communities' => id == null ? Routes.communities : Routes.community(id),
    'connections' =>
      id != null
          ? Routes.conversation(id)
          : uri.queryParameters['tab'] == 'requests'
          ? Routes.connectionsRequests
          : Routes.connections,
    'directory' => Routes.directory,
    'mentorship' => Routes.mentorship,
    'polls' => id == null ? Routes.polls : Routes.poll(id),
    'resources' => id == null ? Routes.resources : Routes.resource(id),
    'albums' => id == null ? Routes.albums : Routes.album(id),
    'alumni-map' => Routes.alumniMap,
    'leaderboard' => Routes.leaderboard,
    'referrals' => Routes.referrals,
    'badges' => Routes.badges,
    'calendar' => Routes.calendar,
    'store' => switch (id) {
      null => Routes.store,
      'cart' => Routes.storeCart,
      'orders' || 'callback' => Routes.storeOrders,
      _ => Routes.storeProduct(id),
    },
    'services' => switch (id) {
      null => Routes.services,
      'requests' || 'callback' => Routes.serviceRequests,
      _ => Routes.service(id),
    },
    'business-directory' => switch (id) {
      null => Routes.businesses,
      'mine' => Routes.myBusiness,
      _ => Routes.business(id),
    },
    'spotlights' => id == null ? Routes.spotlights : Routes.spotlight(id),
    'profile' => Routes.profile,
    'settings' => Routes.settings,
    'membership-certificate' => Routes.certificate,
    _ => null,
  };
}

/// The web portal path to open in the browser when the app has no screen for a link.
String? webPathFor(String? actionUrl) {
  if (actionUrl == null || actionUrl.trim().isEmpty) return null;
  final uri = Uri.tryParse(actionUrl.trim());
  if (uri == null || uri.path.isEmpty || uri.path == '/') return null;
  final path = uri.path.startsWith('/') ? uri.path.substring(1) : uri.path;
  return uri.hasQuery ? '$path?${uri.query}' : path;
}

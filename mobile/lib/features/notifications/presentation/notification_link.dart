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
    'events' => id == null ? Routes.events : Routes.event(id),
    'contributions' => id == null ? Routes.give : Routes.campaign(id),
    'campaigns' => id == null ? Routes.give : Routes.campaign(id),
    'news' => id == null ? Routes.news : Routes.newsPost(id),
    'directory' => Routes.directory,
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

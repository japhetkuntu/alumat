import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/app/routes.dart';

/// Where in the app an institution's web link leads, or null for links the app doesn't handle.
///
/// Institution links look like `https://{slug}.{platformDomain}/register?ref=…`. The same mapping
/// serves links that open the app and links a member pastes in.
String? appLocationForLink(Uri link, AppConfig config) {
  final slug = _slugOf(link, config);
  if (slug == null) return null;
  final q = link.queryParameters;
  String? param(String key) {
    final v = q[key]?.trim();
    return v == null || v.isEmpty ? null : v;
  }

  return switch (link.path.replaceAll(RegExp(r'/+$'), '')) {
    '/register' => Routes.joinLink(
      slug,
      ref: param('ref'),
      community: param('community'),
      src: param('src')?.toLowerCase(),
      ob: param('ob'),
    ),
    '/reset-password' when param('token') != null && param('email') != null =>
      Routes.resetPasswordLink(slug, token: param('token')!, email: param('email')!),
    _ => null,
  };
}

/// Reads a pasted link. People paste with spaces, or without the `https://`.
String? appLocationForText(String text, AppConfig config) {
  var t = text.trim();
  if (t.isEmpty) return null;
  if (!t.contains('://')) t = 'https://$t';
  final uri = Uri.tryParse(t);
  return uri == null ? null : appLocationForLink(uri, config);
}

String? _slugOf(Uri link, AppConfig config) {
  if (!link.hasAuthority) return null;
  final host = link.host.toLowerCase();
  final suffix = '.${config.platformDomain.toLowerCase()}';
  if (!host.endsWith(suffix)) return null;
  final slug = host.substring(0, host.length - suffix.length);
  // One plain label only: other subdomains (admin areas and the like) are not institutions.
  return RegExp(r'^[a-z0-9][a-z0-9-]*$').hasMatch(slug) ? slug : null;
}

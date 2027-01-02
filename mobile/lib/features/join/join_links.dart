import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/app/routes.dart';

/// Where in the app an institution's web link leads, or null for links the app doesn't handle.
///
/// Institution links look like `https://{slug}.{platformDomain}/register?ref=…`. The same mapping
/// serves links that open the app and links a member pastes in.
String? appLocationForLink(Uri link, AppConfig config) {
  final slug = _slugOf(link, config);
  return slug == null ? null : _locationFor(link, slug);
}

/// The same for a link on an institution's own domain, once [slug] is known for it.
String? _locationFor(Uri link, String slug) {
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
  final uri = _linkIn(text);
  return uri == null ? null : appLocationForLink(uri, config);
}

/// Like [appLocationForText], and also knows links on an institution's own domain
/// (`https://alumni.school.edu/register?ref=…`): [slugOfDomain] says whose domain it is, or null
/// when it is nobody's. Only asked about links that lead somewhere in the app.
Future<String?> findAppLocationForText(
  String text,
  AppConfig config,
  Future<String?> Function(String domain) slugOfDomain,
) async {
  final known = appLocationForText(text, config);
  if (known != null) return known;
  final uri = _linkIn(text);
  if (uri == null || uri.scheme != 'https' || !uri.host.contains('.')) return null;
  final host = uri.host.toLowerCase();
  final platform = config.platformDomain.toLowerCase();
  if (host == platform || host.endsWith('.$platform')) return null;
  if (_locationFor(uri, '-') == null) return null;
  final slug = await slugOfDomain(host);
  return slug == null ? null : _locationFor(uri, slug);
}

Uri? _linkIn(String text) {
  var t = text.trim();
  if (t.isEmpty) return null;
  if (!t.contains('://')) t = 'https://$t';
  return Uri.tryParse(t);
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

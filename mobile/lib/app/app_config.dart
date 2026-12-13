import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_config.g.dart';

enum AppEnvironment { dev, staging, prod }

/// Where the app finds the API. Values come from `env/<flavor>.json`, passed with
/// `--dart-define-from-file`.
///
/// Each institution is reached at its own address (`https://{slug}.{platformDomain}/api/v1/`): the
/// API works out the institution from the address. Platform-level calls (sign-in before an
/// institution is chosen) go to the platform domain itself.
///
/// In dev every call goes to [devApiUrl] and names the institution with the `X-Institution-Slug`
/// header instead, which the API honours only in Development.
class AppConfig {
  const AppConfig({
    required this.environment,
    required this.platformDomain,
    this.devApiUrl,
    this.devWebUrl,
  });

  factory AppConfig.fromEnvironment() {
    const env = String.fromEnvironment('APP_ENV', defaultValue: 'dev');
    const domain = String.fromEnvironment('PLATFORM_DOMAIN', defaultValue: 'localhost');
    const devUrl = String.fromEnvironment('DEV_API_URL');
    const devWeb = String.fromEnvironment('DEV_WEB_URL');
    if (devUrl.isNotEmpty && !isLocalAddress(devUrl)) {
      // The live API picks the community from the address and ignores the header, so this
      // setup gets as far as the email code, then every community fails to open.
      throw StateError(
        'DEV_API_URL is $devUrl, which is not a local server. Dev mode names the community '
        'in a header that only a local API reads. To use the live API, run with '
        'env/prod.json (or env/staging.json) instead.',
      );
    }
    return AppConfig(
      environment: AppEnvironment.values.byName(env),
      platformDomain: domain,
      devApiUrl: devUrl.isEmpty ? null : devUrl,
      devWebUrl: devWeb.isEmpty ? null : devWeb,
    );
  }

  /// Whether [url] is a server on this machine or the local network: the only kind that honours
  /// the dev `X-Institution-Slug` header (the API reads it only in Development).
  static bool isLocalAddress(String url) {
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    if (host == 'localhost' || host.endsWith('.localhost') || host.endsWith('.local')) return true;
    final ip = host.split('.').map(int.tryParse).toList();
    if (ip.length != 4 || ip.contains(null)) return host == '::1' || host == '[::1]';
    final (a, b) = (ip[0]!, ip[1]!);
    return a == 127 || a == 10 || (a == 192 && b == 168) || (a == 172 && b >= 16 && b <= 31);
  }

  final AppEnvironment environment;
  final String platformDomain;
  final String? devApiUrl;

  /// The member web portal in dev, for the few things the app hands over to it.
  final String? devWebUrl;

  /// True when the institution is sent as a header rather than in the address.
  bool get usesSlugHeader => devApiUrl != null;

  String get platformApiBaseUrl => devApiUrl ?? 'https://$platformDomain/api/v1/';

  String institutionApiBaseUrl(String slug) => devApiUrl ?? 'https://$slug.$platformDomain/api/v1/';

  /// A page of the platform's own site, e.g. `terms`: the pages that apply before any community
  /// is chosen.
  Uri platformWebUrl(String path) => Uri.parse('${devWebUrl ?? 'https://$platformDomain'}/$path');

  /// A page of the institution's member portal on the web, e.g. `events/123`.
  Uri institutionWebUrl(String slug, String path) =>
      Uri.parse('${devWebUrl ?? 'https://$slug.$platformDomain'}/$path');
}

@Riverpod(keepAlive: true)
AppConfig appConfig(Ref ref) => AppConfig.fromEnvironment();

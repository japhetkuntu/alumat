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
    return AppConfig(
      environment: AppEnvironment.values.byName(env),
      platformDomain: domain,
      devApiUrl: devUrl.isEmpty ? null : devUrl,
      devWebUrl: devWeb.isEmpty ? null : devWeb,
    );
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

  /// A page of the institution's member portal on the web, e.g. `events/123`.
  Uri institutionWebUrl(String slug, String path) =>
      Uri.parse('${devWebUrl ?? 'https://$slug.$platformDomain'}/$path');
}

@Riverpod(keepAlive: true)
AppConfig appConfig(Ref ref) => AppConfig.fromEnvironment();

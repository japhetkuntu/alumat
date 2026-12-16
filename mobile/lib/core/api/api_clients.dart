import 'package:alumunion_app/app/app_config.dart';
import 'package:alumunion_app/core/api/auth_interceptor.dart';
import 'package:alumunion_app/core/api/connection.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'api_clients.g.dart';

BaseOptions _options(String baseUrl) => BaseOptions(
  baseUrl: baseUrl,
  connectTimeout: const Duration(seconds: 15),
  receiveTimeout: const Duration(seconds: 30),
  contentType: Headers.jsonContentType,
);

/// For calls not tied to an institution: app sign-in before one is chosen.
@Riverpod(keepAlive: true)
Dio platformClient(Ref ref) =>
    Dio(_options(ref.watch(appConfigProvider).platformApiBaseUrl))
      ..interceptors.add(_connection(ref));

ConnectionInterceptor _connection(Ref ref) =>
    ConnectionInterceptor(() => ref.read(connectionProvider.notifier));

/// A client for one institution's API, without signing in (theme, password sign-in, sign-up,
/// redeeming a sign-in code).
@Riverpod(keepAlive: true)
Dio institutionPublicClient(Ref ref, String slug) {
  final config = ref.watch(appConfigProvider);
  final dio = Dio(_options(config.institutionApiBaseUrl(slug)));
  if (config.usesSlugHeader) dio.options.headers['X-Institution-Slug'] = slug;
  return dio..interceptors.add(_connection(ref));
}

/// The signed-in client for the account being shown. Rebuilt when the member switches account.
@Riverpod(keepAlive: true)
Dio memberClient(Ref ref) {
  final institution = ref.watch(
    sessionControllerProvider.select((s) => s.value?.current?.institution),
  );
  if (institution == null) {
    throw StateError('memberClient used while signed out');
  }
  return ref.watch(accountClientProvider(institution));
}

/// The signed-in client for any saved account. One per account, so two callers never refresh the
/// same tokens at once.
@Riverpod(keepAlive: true)
Dio accountClient(Ref ref, InstitutionSummary institution) {
  final config = ref.watch(appConfigProvider);
  final base = _options(config.institutionApiBaseUrl(institution.slug));
  if (config.usesSlugHeader) base.headers['X-Institution-Slug'] = institution.slug;

  AuthTokens? tokens() {
    for (final s in ref.read(sessionControllerProvider).value?.sessions ?? const <Session>[]) {
      if (s.institution.id == institution.id) return s.tokens;
    }
    return null;
  }

  return Dio(base)
    ..interceptors.add(_connection(ref))
    ..interceptors.add(
      AuthInterceptor(
        readTokens: tokens,
        onTokensChanged: (t) =>
            ref.read(sessionControllerProvider.notifier).tokensChanged(institution.id, t),
        retryClient: Dio(base.copyWith()),
      ),
    );
}

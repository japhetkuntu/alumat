import 'package:alumunion_app/core/session/session.dart';
import 'package:dio/dio.dart';

/// Adds the account's access token to every request, and on a 401 refreshes it once and retries.
///
/// A [QueuedInterceptor] handles one error at a time, so when several requests fail together only
/// the first refreshes; the rest see the token has already changed and just retry with it.
class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({
    required this.readTokens,
    required this.onTokensChanged,
    required this.retryClient,
  });

  /// The account's current tokens, read fresh each time.
  final AuthTokens? Function() readTokens;

  /// Saves refreshed tokens, or null when the session can't be refreshed (it has ended).
  final Future<void> Function(AuthTokens? tokens) onTokensChanged;

  /// A client with the same address but no interceptors, for the refresh call and retries.
  final Dio retryClient;

  static const _retried = 'auth_retried';

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final tokens = readTokens();
    if (tokens != null) options.headers['Authorization'] = 'Bearer ${tokens.accessToken}';
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final request = err.requestOptions;
    final tokens = readTokens();
    if (err.response?.statusCode != 401 || request.extra[_retried] == true || tokens == null) {
      return handler.next(err);
    }

    final sentWith = request.headers['Authorization'];
    var current = tokens;
    if (sentWith == 'Bearer ${tokens.accessToken}') {
      final AuthTokens? refreshed;
      try {
        refreshed = await _refresh(tokens);
      } on DioException {
        // No answer (offline, timeout): keep the session and let this request fail.
        return handler.next(err);
      }
      await onTokensChanged(refreshed);
      if (refreshed == null) return handler.next(err);
      current = refreshed;
    }

    try {
      request
        ..extra[_retried] = true
        ..headers['Authorization'] = 'Bearer ${current.accessToken}';
      handler.resolve(await retryClient.fetch<dynamic>(request));
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  /// New tokens, or null when the server refuses (the session has ended). Throws when there is no
  /// answer at all, so a dropped connection never signs anyone out.
  Future<AuthTokens?> _refresh(AuthTokens tokens) async {
    try {
      final response = await retryClient.post<Map<String, dynamic>>(
        'auth/refreshtoken',
        data: {'accessToken': tokens.accessToken, 'refreshToken': tokens.refreshToken},
      );
      final data = response.data?['data'];
      final fresh = data is Map<String, dynamic> ? (data['tokens'] ?? data) : null;
      if (fresh is! Map<String, dynamic> || fresh['accessToken'] is! String) return null;
      return AuthTokens(
        accessToken: fresh['accessToken'] as String,
        refreshToken: (fresh['refreshToken'] as String?) ?? tokens.refreshToken,
      );
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == null || status >= 500) rethrow; // no answer, or a server fault: not a refusal
      return null;
    }
  }
}

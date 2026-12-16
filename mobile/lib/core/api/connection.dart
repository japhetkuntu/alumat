import 'dart:async';

import 'package:alumunion_app/app/app_config.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the server answers at the moment: true until a request fails to connect.
final connectionProvider = NotifierProvider<ConnectionWatcher, bool>(ConnectionWatcher.new);

/// Asks the server for anything at all; true when it answers. Replaced in tests.
final connectionProbeProvider = Provider<Future<bool> Function()>((ref) {
  final url = ref.watch(appConfigProvider).platformApiBaseUrl;
  return () async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 4),
        receiveTimeout: const Duration(seconds: 4),
        validateStatus: (_) => true,
      ),
    );
    try {
      await dio.get<void>(url);
      return true;
    } on DioException {
      return false;
    } finally {
      dio.close();
    }
  };
});

/// Whether [error] means the request never reached the server.
bool isConnectionFailure(DioException error) =>
    error.response == null &&
    (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout);

class ConnectionWatcher extends Notifier<bool> {
  Timer? _timer;
  bool _probing = false;

  static const every = Duration(seconds: 4);

  @override
  bool build() {
    ref.onDispose(() => _timer?.cancel());
    return true;
  }

  /// A request could not connect. Until the server answers again, checks for it every [every].
  void lost() {
    if (!state) return;
    state = false;
    _timer = Timer.periodic(every, (_) => unawaited(check()));
  }

  /// The server answered something.
  void found() {
    if (state) return;
    _timer?.cancel();
    _timer = null;
    state = true;
  }

  Future<void> check() async {
    if (state || _probing) return;
    _probing = true;
    try {
      if (await ref.read(connectionProbeProvider)() && ref.mounted) found();
    } finally {
      _probing = false;
    }
  }
}

/// Tells the [ConnectionWatcher] how each request went.
class ConnectionInterceptor extends Interceptor {
  ConnectionInterceptor(this._watcher);

  final ConnectionWatcher Function() _watcher;

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    _watcher().found();
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (isConnectionFailure(err)) {
      _watcher().lost();
    } else if (err.response != null) {
      _watcher().found();
    }
    handler.next(err);
  }
}

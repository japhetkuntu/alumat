import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/api/connection.dart';
import 'package:alumunion_app/core/widgets/connection_banner.dart';
import 'package:alumunion_app/core/widgets/loading_state.dart';
import 'package:alumunion_app/core/widgets/states.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  DioException failure(DioExceptionType type) =>
      DioException(requestOptions: RequestOptions(), type: type);

  test('only a request that could not connect counts as offline', () {
    expect(ApiException.fromDio(failure(DioExceptionType.connectionError)).offline, isTrue);
    expect(ApiException.fromDio(failure(DioExceptionType.connectionTimeout)).offline, isTrue);
    expect(ApiException.fromDio(failure(DioExceptionType.receiveTimeout)).offline, isFalse);
    final refused = DioException(
      requestOptions: RequestOptions(),
      response: Response<dynamic>(requestOptions: RequestOptions(), statusCode: 500),
    );
    expect(ApiException.fromDio(refused).offline, isFalse);
  });

  testWidgets('the banner shows while offline and says when the connection is back', (
    tester,
  ) async {
    var reachable = false;
    final container = ProviderContainer(
      overrides: [connectionProbeProvider.overrideWithValue(() async => reachable)],
    );
    addTearDown(container.dispose);
    var retries = 0;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: ErrorState(
              error: const ApiException('offline', offline: true),
              onRetry: () => retries++,
            ),
            bottomNavigationBar: const ConnectionBanner(),
          ),
        ),
      ),
    );
    expect(find.text('No internet connection'), findsNothing);

    container.read(connectionProvider.notifier).lost();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('No internet connection'), findsOneWidget);
    expect(find.text("You're offline"), findsOneWidget);

    // Still unreachable: nothing changes, nothing is retried.
    await tester.pump(ConnectionWatcher.every);
    expect(container.read(connectionProvider), isFalse);
    expect(retries, 0);

    reachable = true;
    await tester.pump(ConnectionWatcher.every);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Back online'), findsOneWidget);
    expect(retries, 1);

    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Back online'), findsNothing);
  });

  testWidgets('a load that drags on says so', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: LoadingCaption(Loading.event))));
    expect(find.text('Getting the event details'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Taking longer than usual. Hang on…'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}

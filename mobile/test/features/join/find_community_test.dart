import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/core/api/api_clients.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/features/join/data/join_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  late List<Map<String, Object?>> listed;
  var fails = false;
  late FakeAdapter adapter;

  setUp(() {
    fails = false;
    listed = [
      {'slug': 'demo', 'name': 'Demo Alumni'},
      {'slug': 'umat', 'name': 'UMaT Alumni'},
    ];
    adapter = FakeAdapter((r) {
      if (r.path == 'app/communities') {
        if (fails) return (500, {'code': 500, 'message': 'boom'});
        final q = (r.queryParameters['q'] as String? ?? '').toLowerCase();
        return (
          200,
          ok([
            for (final c in listed)
              if ('${c['name']}'.toLowerCase().contains(q)) c,
          ]),
        );
      }
      if (r.path == 'public/institution/theme') {
        return (200, ok({'institutionId': 'i1', 'slug': 'umat', 'displayName': 'UMaT Alumni'}));
      }
      return (200, ok(<Object?>[]));
    });
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2760);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final dio = Dio(BaseOptions(baseUrl: 'https://localhost/api/v1/'))..httpClientAdapter = adapter;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(InMemorySessionStore()),
          FakeMemberServer().override,
          platformClientProvider.overrideWithValue(dio),
          joinRepositoryProvider.overrideWithValue(JoinRepository((_) => dio)),
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Join a community'));
    await tester.tap(find.text('Join a community'));
    await tester.pumpAndSettle();
  }

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the listed communities and narrows them as you type', (tester) async {
    await open(tester);
    expect(find.text('Demo Alumni'), findsOneWidget);
    expect(find.text('UMaT Alumni'), findsOneWidget);

    await search(tester, 'umat');
    expect(find.text('Demo Alumni'), findsNothing);
    expect(find.text('UMaT Alumni'), findsOneWidget);
  });

  testWidgets('tapping one opens its sign-up', (tester) async {
    await open(tester);
    await tester.tap(find.text('UMaT Alumni'));
    await tester.pumpAndSettle();
    expect(find.text('Join UMaT Alumni'), findsOneWidget);
  });

  testWidgets('no match says so and still offers the link', (tester) async {
    await open(tester);
    await search(tester, 'zzz');
    expect(find.text('No match for “zzz”'), findsOneWidget);
    expect(find.text('I have a sign-up link'), findsOneWidget);
  });

  testWidgets('with nobody listed yet, points to the sign-up link', (tester) async {
    listed = [];
    await open(tester);
    expect(find.text('Join with your sign-up link'), findsOneWidget);
  });

  testWidgets('a failed search can be tried again', (tester) async {
    fails = true;
    await open(tester);
    expect(find.text("Couldn't search just now"), findsOneWidget);

    fails = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Demo Alumni'), findsOneWidget);
  });
}

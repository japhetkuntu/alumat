import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  Future<void> openHome(WidgetTester tester, FakeMemberServer server) async {
    // An iPhone 8 or SE: the narrowest the app is used at. Tall, so the whole page is built.
    tester.view.physicalSize = const Size(750, 6000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            InMemorySessionStore(SessionState(sessions: [session('a')], currentInstitutionId: 'a')),
          ),
          server.override,
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Home shows open fundraisers, without repeating dues', (tester) async {
    await openHome(tester, FakeMemberServer());
    expect(find.text('Fundraisers'), findsOneWidget);
    expect(find.text('Science Lab Fund'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with no fundraiser Home leaves the section out', (tester) async {
    // Every list of campaigns comes back holding only the dues.
    Object? duesOnly(Object? body) => switch (body) {
      {'data': {'results': final List<Object?> items}}
          when items.contains(FakeMemberServer.fundraiser) =>
        {
          ...body as Map<String, Object?>,
          'data': {
            ...(body as Map)['data'] as Map<String, Object?>,
            'results': [
              for (final i in items)
                if (!identical(i, FakeMemberServer.fundraiser)) i,
            ],
          },
        },
      _ => body,
    };
    await openHome(tester, FakeMemberServer(rewrite: duesOnly));
    expect(find.text('Upcoming events'), findsWidgets);
    expect(find.text('Fundraisers'), findsNothing);
  });

  testWidgets('Home says who is waiting on the member, and takes them there', (tester) async {
    await openHome(tester, FakeMemberServer());
    expect(find.textContaining('to connect'), findsOneWidget);
    expect(find.textContaining('vote'), findsWidgets);
    await tester.tap(find.textContaining('to connect'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('with polls and introductions off, Home asks for neither', (tester) async {
    await openHome(tester, FakeMemberServer(disabledFeatures: ['Polls', 'Introductions']));
    expect(find.textContaining('to connect'), findsNothing);
    expect(find.text('Your vote is needed'), findsNothing);
  });
}

import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/core/widgets/tile_map.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_link.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  Future<FakeMemberServer> open(
    WidgetTester tester, {
    void Function(FakeMemberServer)? setUp,
  }) async {
    tester.view.physicalSize = const Size(1206, 2622);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final server = FakeMemberServer();
    setUp?.call(server);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            InMemorySessionStore(SessionState(sessions: [session('a')], currentInstitutionId: 'a')),
          ),
          mapTilesEnabledProvider.overrideWithValue(false),
          server.override,
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Community map'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Community map'));
    await tester.pumpAndSettle();
    return server;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.scrollUntilVisible(find.text(text), 120, scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  test('a place survives the trip to the map and back', () {
    for (final p in const [GeoPoint(6.7, -1.6), GeoPoint(51.5, -0.1), GeoPoint(-33.9, 151.2)]) {
      final back = Mercator.unproject(Mercator.project(p));
      expect(back.latitude, closeTo(p.latitude, 0.0001));
      expect(back.longitude, closeTo(p.longitude, 0.0001));
    }
  });

  test('a notification about the map opens it', () {
    expect(appRouteFor('/alumni-map'), '/alumni-map');
  });

  testWidgets('members are listed by place, busiest first', (tester) async {
    await open(tester);

    expect(find.text('3 members in 2 places'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Kumasi, Ghana')).dy,
      lessThan(tester.getTopLeft(find.text('London, UK')).dy),
    );
  });

  testWidgets('a place opens the people who live there', (tester) async {
    await open(tester);
    await tapText(tester, 'Kumasi, Ghana');

    expect(find.text('Kofi Boateng'), findsOneWidget);
    expect(find.text('Esi Sarpong'), findsOneWidget);
    expect(find.text('Afia Owusu'), findsNothing);
  });

  testWidgets('search narrows by name or place', (tester) async {
    await open(tester);

    await tester.enterText(find.byType(TextField), 'london');
    await tester.pumpAndSettle();
    expect(find.text('1 member in 1 place'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'nobody at all');
    await tester.pumpAndSettle();
    expect(find.text('Nobody on the map matches that'), findsOneWidget);
  });

  testWidgets('with nobody on it yet, it invites the first', (tester) async {
    await open(tester, setUp: (s) => s.mapMembers = []);

    expect(find.text('Add yourself to the map'), findsOneWidget);
    expect(find.text("Nobody is on the map yet. You'd be the first."), findsOneWidget);
  });

  testWidgets('adding yourself sends a rounded pin and the town', (tester) async {
    final server = await open(tester);
    await tapText(tester, 'Add yourself to the map');

    await tester.enterText(find.byType(TextField), 'Tarkwa, Ghana');
    await tester.tap(find.text('Put me on the map'));
    await tester.pumpAndSettle();

    expect(server.profileSaved, {
      'ShowOnAlumniMap': 'true',
      'MapLatitude': '7.5',
      'MapLongitude': '-1.2',
      'Location': 'Tarkwa, Ghana',
    });
    expect(find.text("You're on the map"), findsWidgets);
  });

  testWidgets('a pin needs a town', (tester) async {
    final server = await open(tester);
    await tapText(tester, 'Add yourself to the map');

    await tester.tap(find.text('Put me on the map'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your town or city.'), findsOneWidget);
    expect(server.profileSaved, isNull);
  });

  testWidgets('a member on the map can take themselves off, after confirming', (tester) async {
    final server = await open(
      tester,
      setUp: (s) => s.mapMembers = [
        {
          'id': 'member-a',
          'firstName': 'Ama',
          'lastName': 'Mensah',
          'location': 'Obuasi, Ghana',
          'latitude': 6.2,
          'longitude': -1.7,
        },
      ],
    );
    expect(find.text('Add yourself to the map'), findsNothing);
    await tapText(tester, "You're on the map");

    await tester.tap(find.text('Take me off the map'));
    await tester.pumpAndSettle();
    expect(server.profileSaved, isNull);

    await tester.tap(find.text('Take me off'));
    await tester.pumpAndSettle();
    expect(server.profileSaved, {'ShowOnAlumniMap': 'false'});
  });
}

import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_link.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  Future<FakeMemberServer> openCalendar(
    WidgetTester tester, {
    void Function(FakeMemberServer)? setUp,
    List<String> disabledFeatures = const [],
  }) async {
    tester.view.physicalSize = const Size(1206, 2622); // iPhone 17 Pro at 3x
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final server = FakeMemberServer(disabledFeatures: disabledFeatures);
    setUp?.call(server);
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
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Calendar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calendar'));
    await tester.pumpAndSettle();
    return server;
  }

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .descendant(of: find.byType(RefreshIndicator), matching: find.byType(Scrollable))
          .first,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Mine starts with what needs the member: their unpaid dues', (tester) async {
    await openCalendar(tester);

    expect(find.text('Calendar'), findsOneWidget);
    expect(find.text(DateFormat.yMMMM().format(DateTime.now())), findsOneWidget);
    await scrollTo(tester, find.text('2026 Annual Dues'));
    expect(find.text('Due'), findsOneWidget);
    expect(find.textContaining('Dues deadline · GH₵150'), findsOneWidget);
    // Not going, and fundraisers are never "theirs" until Everything.
    expect(find.text('Homecoming Picnic'), findsNothing);
    expect(find.text('Science Lab Fund'), findsNothing);
  });

  testWidgets('Everything adds every event and fundraiser deadline', (tester) async {
    await openCalendar(tester);

    await tester.tap(find.text('Everything'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Science Lab Fund'));
    expect(find.text('Homecoming Picnic'), findsOneWidget);
    expect(find.textContaining('Campus Park'), findsOneWidget);
    expect(find.textContaining('Fundraiser closes · GH₵50.00 suggested'), findsOneWidget);
  });

  testWidgets('events they are going to and dues they have paid are marked done', (tester) async {
    await openCalendar(
      tester,
      setUp: (s) {
        s.going.add('ev1');
        s.paidCampaigns.addAll(['c1', 'f1']);
      },
    );

    await scrollTo(tester, find.text('Homecoming Picnic'));
    expect(find.text('Going'), findsOneWidget);
    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('Due'), findsNothing);

    // Back to the top, where the Mine / Everything control is.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Everything'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Given'));
    expect(find.text('Given'), findsOneWidget);
  });

  testWidgets('picking a day lists what is on it, and an entry opens', (tester) async {
    await openCalendar(tester);
    await tester.tap(find.text('Everything'));
    await tester.pumpAndSettle();

    expect(find.text('Nothing on this day.'), findsOneWidget); // today is empty
    final soon = DateTime.now().add(const Duration(days: 10));
    if (soon.month != DateTime.now().month) {
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
    }
    final day = find.bySemanticsLabel(
      RegExp(
        '^${RegExp.escape(DateFormat(soon.year == DateTime.now().year ? 'EEEE d MMMM' : 'EEEE d MMMM y').format(soon))}, 3 things on',
      ),
    );
    expect(day, findsOneWidget);
    await tester.tap(day);
    await tester.pumpAndSettle();

    expect(
      find.text(
        DateFormat(soon.year == DateTime.now().year ? 'EEEE d MMMM' : 'EEEE d MMMM y').format(soon),
      ),
      findsOneWidget,
    );
    expect(find.text('Nothing on this day.'), findsNothing);
    expect(find.text('Homecoming Picnic'), findsWidgets);
    expect(find.text('Science Lab Fund'), findsWidgets);

    await tester.tap(find.text('Homecoming Picnic').first);
    await tester.pumpAndSettle();
    expect(find.text('Campus Park'), findsWidgets); // the event's own screen
    expect(find.text('Everything'), findsNothing);
  });

  testWidgets('only switched-on sources show', (tester) async {
    await openCalendar(tester, disabledFeatures: ['Events']);
    await tester.tap(find.text('Everything'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Science Lab Fund'));
    expect(find.text('Homecoming Picnic'), findsNothing);
  });

  testWidgets('More has no Calendar when it is switched off or has nothing to show', (
    tester,
  ) async {
    for (final off in [
      {'Calendar'},
      {'Events', 'Contributions'},
    ]) {
      tester.view.physicalSize = const Size(1206, 2622);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final server = FakeMemberServer(disabledFeatures: off.toList());
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sessionStoreProvider.overrideWithValue(
              InMemorySessionStore(
                SessionState(sessions: [session('a')], currentInstitutionId: 'a'),
              ),
            ),
            server.override,
          ],
          child: const AlumUnionApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
      await tester.pumpAndSettle();
      expect(find.text('Calendar'), findsNothing, reason: 'off: $off');
    }
  });

  test('a calendar notification link opens the calendar', () {
    expect(appRouteFor('/calendar'), Routes.calendar);
  });
}

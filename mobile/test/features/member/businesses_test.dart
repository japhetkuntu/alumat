import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_link.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  /// Scrolls the form until [target] is built and on screen, from the top when [fromTop].
  Future<void> reveal(WidgetTester tester, Finder target, {bool fromTop = false}) async {
    final list = find
        .descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable))
        .first;
    if (fromTop) {
      await tester.drag(list, const Offset(0, 5000));
      await tester.pumpAndSettle();
    }
    await tester.scrollUntilVisible(target, 200, scrollable: list);
    await tester.pumpAndSettle();
  }

  Future<FakeMemberServer> openBusinesses(
    WidgetTester tester, {
    void Function(FakeMemberServer)? setUp,
    List<String> disabled = const [],
  }) async {
    tester.view.physicalSize = const Size(1206, 2622); // iPhone 17 Pro at 3x
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final server = FakeMemberServer(disabledFeatures: disabled);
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
    if (disabled.contains('BusinessDirectory')) return server;
    await tester.ensureVisible(find.text('Businesses'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Businesses'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Businesses'));
    await tester.pumpAndSettle();
    return server;
  }

  testWidgets('the directory lists businesses and searches by name', (tester) async {
    final server = await openBusinesses(tester);

    expect(find.text('Nyarko Steel & Fabrication'), findsOneWidget);
    expect(find.text('Kansaworado Industrial Area, Takoradi'), findsOneWidget);
    expect(find.text('OreSight Analytics'), findsOneWidget);
    expect(find.text('List yours'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'ore');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Nyarko Steel & Fabrication'), findsNothing);
    expect(find.text('OreSight Analytics'), findsOneWidget);
    expect(server.paths.where((p) => p == 'GET business-directory').length, greaterThan(1));
  });

  testWidgets('Businesses is not offered when the community has switched it off', (tester) async {
    await openBusinesses(tester, disabled: const ['BusinessDirectory']);
    expect(find.text('Businesses'), findsNothing);
  });

  testWidgets('a business shows who runs it and every way to reach it', (tester) async {
    await openBusinesses(tester);
    await tester.tap(find.text('Nyarko Steel & Fabrication'));
    await tester.pumpAndSettle();

    expect(find.text('Run by Kwame Nyarko'), findsOneWidget);
    expect(find.text('See it on the map'), findsOneWidget);
    expect(find.text('+233 24 412 7781'), findsOneWidget);
    expect(find.text('works@nyarkosteel.example.com'), findsOneWidget);
    expect(find.text('nyarkosteel.example.com'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.bySemanticsLabel('See the picture'), findsOneWidget);
  });

  testWidgets('a member lists their business: checks, then sends the form for review', (
    tester,
  ) async {
    final server = await openBusinesses(tester);
    await tester.tap(find.text('List yours'));
    await tester.pumpAndSettle();
    expect(find.text('List your business'), findsOneWidget);
    await tester.tap(find.text('Start your listing'));
    await tester.pumpAndSettle();

    await reveal(tester, find.text('Send for review'));
    await tester.tap(find.text('Send for review'));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Say where the business is'), fromTop: true);
    expect(find.text('Say where the business is'), findsOneWidget);
    expect(server.businessForms, isEmpty);

    Future<void> type(String label, String text) async {
      final field = find.widgetWithText(TextField, label);
      await reveal(tester, field, fromTop: true);
      await tester.enterText(field, text);
    }

    await type('Business name', 'Mensah Mine Safety Training');
    await type('Where it is', 'Tarkwa');
    await type(
      'What it does',
      'First aid, confined-space and working-at-height courses for mine crews.',
    );
    await type('Website', 'mensahsafety.example.com');
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Send for review'));
    await tester.tap(find.text('Send for review'));
    await tester.pumpAndSettle();

    final (method, form) = server.businessForms.single;
    expect(method, 'POST');
    expect(form['businessName'], 'Mensah Mine Safety Training');
    expect(form['websiteUrl'], 'https://mensahsafety.example.com');
    expect(form['files'], isEmpty);
    expect(find.textContaining('Sent for review'), findsOneWidget);
    expect(find.text('Waiting for review'), findsOneWidget);
    expect(find.text('Withdraw listing'), findsOneWidget);
  });

  testWidgets('a rejected listing shows what the reviewer said, and changing it sends it again', (
    tester,
  ) async {
    final server = await openBusinesses(
      tester,
      setUp: (s) => s.myBusiness = {
        'id': 'mine',
        'businessName': 'Mensah Mine Safety',
        'description': 'Safety courses for mine crews.',
        'location': 'Tarkwa',
        'phoneNumber': '+233 20 555 0101',
        'status': 'Rejected',
        'adminNotes': 'Please add what courses you run and where.',
      },
    );
    expect(find.text('Your business'), findsOneWidget);
    await tester.tap(find.text('Your business'));
    await tester.pumpAndSettle();

    expect(find.text('Not approved'), findsOneWidget);
    expect(find.text('Please add what courses you run and where.'), findsOneWidget);
    expect(find.text('Withdraw listing'), findsNothing);

    await tester.tap(find.text('Change listing'));
    await tester.pumpAndSettle();
    final about = find.widgetWithText(TextField, 'What it does');
    await tester.enterText(
      about,
      'First aid, confined-space and working-at-height courses, run at our Tarkwa centre or on site.',
    );
    await reveal(tester, find.text('Send for review again'));
    await tester.tap(find.text('Send for review again'));
    await tester.pumpAndSettle();

    final (method, form) = server.businessForms.single;
    expect(method, 'PUT mine');
    expect(form['phoneNumber'], '+233 20 555 0101');
    expect(find.text('Sent for review again.'), findsOneWidget);
  });

  testWidgets('a live listing can be hidden from the directory', (tester) async {
    final server = await openBusinesses(
      tester,
      setUp: (s) => s.myBusiness = {
        'id': 'mine',
        'businessName': 'Mensah Mine Safety',
        'description': 'Safety courses for mine crews.',
        'location': 'Tarkwa',
        'email': 'train@mensahsafety.example.com',
        'status': 'Approved',
      },
    );
    await tester.tap(find.text('Your business'));
    await tester.pumpAndSettle();
    expect(find.text('Live'), findsOneWidget);

    await tester.tap(find.text('Hide from the directory'));
    await tester.pumpAndSettle();
    expect(server.paths, contains('PUT business-directory/mine/hide'));
    expect(find.text('Hidden'), findsOneWidget);
    expect(find.text('Show in the directory'), findsOneWidget);
  });

  test('business links open the matching screen', () {
    expect(appRouteFor('/business-directory'), Routes.businesses);
    expect(appRouteFor('/business-directory/mine'), Routes.myBusiness);
    expect(appRouteFor('/business-directory/b1'), Routes.business('b1'));
  });
}

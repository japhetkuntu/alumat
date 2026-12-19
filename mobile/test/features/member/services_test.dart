import 'dart:convert';

import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/core/text/plain_text.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_link.dart';
import 'package:alumunion_app/features/services/domain/service_models.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  Future<FakeMemberServer> openServices(
    WidgetTester tester, {
    void Function(FakeMemberServer)? setUp,
  }) async {
    tester.view.physicalSize = const Size(1206, 2622); // iPhone 17 Pro at 3x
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
          server.override,
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Services'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Services'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Services'));
    await tester.pumpAndSettle();
    return server;
  }

  testWidgets('services list with their price and a plain summary', (tester) async {
    await openServices(tester);

    expect(find.text('Official academic transcript'), findsOneWidget);
    expect(find.text('GH₵120.00'), findsOneWidget);
    expect(
      find.text('A full record of your courses and grades, sealed by the Registry.'),
      findsOneWidget,
    );
    expect(find.text('Letter of introduction'), findsOneWidget);
    expect(find.text('Your requests'), findsOneWidget);
  });

  testWidgets('Services is not offered when the community has switched it off', (tester) async {
    tester.view.physicalSize = const Size(1206, 2622);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final server = FakeMemberServer(disabledFeatures: const ['Services']);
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
    expect(find.text('Services'), findsNothing);
  });

  testWidgets('a request needs its answers, then sends them as a form and pays', (tester) async {
    final server = await openServices(tester);
    await tester.tap(find.text('Official academic transcript'));
    await tester.pumpAndSettle();

    expect(find.text('What happens after you send it'), findsOneWidget);
    expect(find.text('Printing and sealing'), findsOneWidget);
    expect(find.text('Ghana Card or passport (optional)'), findsOneWidget);

    await tester.tap(find.text('Pay GH₵120.00 and send'));
    await tester.pumpAndSettle();
    expect(find.text('Fill this in to continue'), findsOneWidget);
    expect(server.serviceForms, isEmpty);

    await tester.enterText(find.widgetWithText(TextField, 'Index number'), '9420718');
    await tester.pumpAndSettle();
    expect(find.text('Fill this in to continue'), findsNothing);
    await tester.tap(find.text('Pay GH₵120.00 and send'));
    await tester.pumpAndSettle();
    expect(find.text('Fill this in to continue'), findsOneWidget);

    await tester.ensureVisible(find.text('How you want it'));
    await tester.tap(find.text('How you want it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Courier within Ghana'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pay GH₵120.00 and send'));
    await tester.pumpAndSettle();

    final sent = server.serviceForms.single;
    expect(sent['serviceTypeId'], 'transcript');
    expect(jsonDecode(sent['answersJson']! as String), {
      'index': '9420718',
      'delivery': 'Courier within Ghana',
    });
    expect(sent['callbackUrl'], contains('services/callback'));
    expect(sent['files'], isEmpty);
    expect(find.text('Payment received'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Your requests'), findsOneWidget);
    expect(find.textContaining('Request T4X8K2PA'), findsOneWidget);
  });

  testWidgets('a service that is no longer offered says so', (tester) async {
    final server = await openServices(tester);
    server.serviceTypes.first['status'] = 'Archived';
    await tester.tap(find.text('Official academic transcript'));
    await tester.pumpAndSettle();
    expect(find.text('No longer offered'), findsOneWidget);
  });

  testWidgets('requests show their step, and a request shows the steps, notes and what was sent', (
    tester,
  ) async {
    await openServices(tester);
    await tester.tap(find.text('Your requests'));
    await tester.pumpAndSettle();

    expect(find.text('Checking records'), findsOneWidget);
    expect(find.text('Not paid'), findsOneWidget);

    await tester.tap(find.text('Official academic transcript'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Step 2 of 4: Checking records, now'), findsOneWidget);
    expect(find.text('Your records for 2020 are confirmed.'), findsOneWidget);
    expect(find.text('What you sent'), findsOneWidget);
    expect(find.text('Index number'), findsOneWidget);
    expect(find.text('9420718'), findsOneWidget);
    expect(find.text('How you want it'), findsOneWidget);
    expect(find.text('Ghana Card or passport'), findsOneWidget);
    expect(find.text('View file'), findsOneWidget);
  });

  testWidgets('an unpaid request can check its payment again', (tester) async {
    await openServices(tester);
    await tester.tap(find.text('Your requests'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Letter of introduction'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Paystack has not confirmed this payment yet'), findsOneWidget);
    await tester.tap(find.text('Check payment'));
    await tester.pumpAndSettle();
    expect(find.text('Payment received. Your request is on its way.'), findsOneWidget);
  });

  test('a request is done only at the last step, and unpaid or failed before that', () {
    final r = ServiceRequest(
      id: 'x',
      createdAt: DateTime(2026),
      paymentStatus: 'Successful',
      currentStage: 'Signed',
    );
    expect(r.stateFor(const ['Received', 'Signed']), RequestState.done);
    expect(r.stateFor(const ['Received', 'Signed', 'Collected']), RequestState.inProgress);
    expect(r.copyWith(paymentStatus: 'Pending').stateFor(const []), RequestState.unpaid);
    expect(r.copyWith(paymentStatus: 'Failed').stateFor(const []), RequestState.failed);
  });

  test('formatted descriptions become one plain line', () {
    expect(plainText('<p>One &amp; two</p><ul><li>three</li></ul>'), 'One & two three');
  });

  test('links to services open in the app', () {
    expect(appRouteFor('https://a.test/services'), Routes.services);
    expect(appRouteFor('/services/requests'), Routes.serviceRequests);
    expect(appRouteFor('/services/callback?reference=x'), Routes.serviceRequests);
    expect(appRouteFor('/services/s1'), Routes.service('s1'));
  });
}

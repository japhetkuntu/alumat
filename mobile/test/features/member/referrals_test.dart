import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_link.dart';
import 'package:alumunion_app/features/referrals/domain/referral_models.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  Future<FakeMemberServer> openReferrals(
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
    await tester.ensureVisible(find.text('Referrals'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Referrals'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Referrals'));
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

  testWidgets("the member's link carries their code to the community's sign-up page", (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
      call,
    ) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await openReferrals(tester);

    expect(find.textContaining('register?ref=AMAMEN-7F3K2Q'), findsOneWidget);
    expect(find.text('Share link'), findsOneWidget);
    await tester.tap(find.text('Copy'));
    await tester.pump();
    expect(copied, endsWith('/register?ref=AMAMEN-7F3K2Q'));
    expect(find.text('Link copied'), findsOneWidget);
  });

  testWidgets('points, place and how many joined or paid dues', (tester) async {
    await openReferrals(tester);

    expect(find.text('35'), findsOneWidget);
    expect(find.text('3rd'), findsOneWidget);
    await scrollTo(tester, find.text('Joined').first);
    expect(find.text('Joined'), findsWidgets);
    expect(find.text('Paid dues'), findsWidgets);
  });

  testWidgets('with no points yet there is no place to show', (tester) async {
    await openReferrals(tester, setUp: (s) => s.referralInfo = const ReferralFixture());
    expect(find.text('Not yet'), findsOneWidget);
  });

  testWidgets('each invitation shows the person once they join, with how far they have come', (
    tester,
  ) async {
    await openReferrals(tester);
    await scrollTo(tester, find.text('Kwesi Boateng'));

    expect(find.text('3 sent · 2 joined'), findsOneWidget);
    expect(find.text('yaw.darko@example.com'), findsOneWidget);
    expect(find.text('Invited'), findsOneWidget);
    expect(find.text('Musa Osei'), findsOneWidget);
    // Kwesi paid: his row says so.
    expect(
      find.descendant(
        of: find.ancestor(of: find.text('Kwesi Boateng'), matching: find.byType(Row)).first,
        matching: find.text('Paid dues'),
      ),
      findsOneWidget,
    );
  });

  testWidgets("an invitation checks the address, sends it, and shows the server's answer", (
    tester,
  ) async {
    final server = await openReferrals(tester);
    await scrollTo(tester, find.text('Send invitation'));

    await tester.enterText(find.widgetWithText(TextField, 'Their email address'), 'not an email');
    await tester.tap(find.text('Send invitation'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(server.invitesSent, isEmpty);

    await tester.enterText(
      find.widgetWithText(TextField, 'Their email address'),
      ' efua.ankrah@example.com ',
    );
    await tester.tap(find.text('Send invitation'));
    await tester.pumpAndSettle();

    expect(server.invitesSent, ['efua.ankrah@example.com']);
    expect(find.textContaining('If they are not a member yet'), findsOneWidget);
    await scrollTo(tester, find.text('efua.ankrah@example.com'));
    expect(find.text('4 sent · 2 joined'), findsOneWidget);
  });

  testWidgets("the server's refusal shows under the field", (tester) async {
    await openReferrals(tester);
    await scrollTo(tester, find.text('Send invitation'));

    await tester.enterText(
      find.widgetWithText(TextField, 'Their email address'),
      'yaw.darko@example.com',
    );
    await tester.tap(find.text('Send invitation'));
    await tester.pumpAndSettle();

    expect(find.text("You've already sent an invitation to this email."), findsOneWidget);
  });

  testWidgets('top referrers, with the member marked', (tester) async {
    await openReferrals(tester);
    await scrollTo(tester, find.text('Ama Mensah'));

    expect(find.text('Esther Dogbe'), findsOneWidget);
    expect(find.text('60'), findsOneWidget);
    expect(find.text('3 joined · 2 paid dues'), findsOneWidget);
    expect(find.text('You'), findsOneWidget);
  });

  testWidgets('a community without referrals has no row for them', (tester) async {
    tester.view.physicalSize = const Size(1206, 2622);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            InMemorySessionStore(SessionState(sessions: [session('a')], currentInstitutionId: 'a')),
          ),
          FakeMemberServer(disabledFeatures: ['Referrals']).override,
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
    await tester.pumpAndSettle();
    expect(find.text('Referrals'), findsNothing);
  });

  test('a referral is named by its person once they join, by its address until then', () {
    final at = DateTime(2026);
    expect(
      Referral(id: 'a', createdAt: at, referredEmail: 'x@y.com', referredMemberName: 'Kofi').who,
      'x@y.com',
    );
    expect(
      Referral(
        id: 'a',
        createdAt: at,
        referredEmail: 'x@y.com',
        referredMemberName: 'Kofi',
        status: 'Registered',
      ).who,
      'Kofi',
    );
  });

  test('notification links open referrals', () {
    expect(appRouteFor('/referrals'), Routes.referrals);
  });
}

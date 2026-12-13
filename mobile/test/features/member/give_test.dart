import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/core/viewer/gallery_screen.dart';
import 'package:alumunion_app/core/widgets/html_body.dart';
import 'package:alumunion_app/features/give/domain/give_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  Future<FakeMemberServer> openGive(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final server = FakeMemberServer();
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
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Give')));
    await tester.pumpAndSettle();
    return server;
  }

  testWidgets('Give lists dues first, then fundraisers, with their progress', (tester) async {
    await openGive(tester);

    expect(find.text('2026 Annual Dues'), findsOneWidget);
    expect(find.textContaining('40 of 100 members paid'), findsOneWidget);
    expect(find.text('Science Lab Fund'), findsOneWidget);
    expect(find.textContaining('raised of'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('2026 Annual Dues')).dy,
      lessThan(tester.getTopLeft(find.text('Science Lab Fund')).dy),
    );
  });

  testWidgets('giving twice the suggested amount sends that amount and confirms it', (
    tester,
  ) async {
    final server = await openGive(tester);

    await tester.tap(find.text('Science Lab Fund'));
    await tester.pumpAndSettle();
    expect(find.text('Pay GH₵50.00'), findsOneWidget);

    await tester.tap(find.text('GH₵100'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pay GH₵100.00'));
    await tester.pumpAndSettle();

    expect(server.payments.single['path'], 'contributions/paystack/initiate');
    expect(server.payments.single['amount'], 100);
    expect(server.payments.single['callbackUrl'], contains('contributions/callback'));
    expect(find.text('Payment received'), findsOneWidget);
  });

  testWidgets('dues go through renewal, and a payment Paystack has not confirmed says so', (
    tester,
  ) async {
    final server = await openGive(tester)
      ..paymentStatus = 'Pending';

    await tester.tap(find.text('2026 Annual Dues'));
    await tester.pumpAndSettle();
    expect(find.text('Or enter your own amount'), findsNothing); // dues are a fixed amount
    await tester.tap(find.text('Pay GH₵150.00'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(server.payments.single['path'], 'contributions/membership/renew');
    expect(find.text('Confirming your payment'), findsOneWidget);

    // After the quick checks run out, the member is told not to pay again.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 3));
    }
    await tester.pump();
    expect(find.text('Still confirming'), findsOneWidget);
    expect(find.text('Check again'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
  });

  test('payment statuses map to the three outcomes the app shows', () {
    PaymentOutcome of(String s) => PaymentStatus(reference: 'r', status: s).outcome;
    expect(of('Successful'), PaymentOutcome.successful);
    expect(of('confirmed'), PaymentOutcome.successful);
    expect(of('Pending'), PaymentOutcome.pending);
    expect(of('Failed'), PaymentOutcome.failed);
    expect(of('Abandoned'), PaymentOutcome.failed);
  });

  testWidgets('the picture of a fundraiser opens full screen, and its back button is labelled', (
    tester,
  ) async {
    await openGive(tester);
    await tester.tap(find.text('Science Lab Fund'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Back'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('See the picture'));
    // The viewer keeps a loading spinner going while the picture loads, so step time instead of settling.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(GalleryScreen), findsOneWidget);
  });

  test('the pictures in formatted text are found in order', () {
    expect(
      htmlImageUrls(
        '<p>Before</p><img src="https://a.test/1.jpg?w=1&amp;q=7"><p><img alt="x" src=\'https://a.test/2.png\'></p>',
      ),
      ['https://a.test/1.jpg?w=1&q=7', 'https://a.test/2.png'],
    );
  });
}

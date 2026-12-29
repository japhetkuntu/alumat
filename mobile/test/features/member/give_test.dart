import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/core/viewer/gallery_screen.dart';
import 'package:alumunion_app/core/widgets/html_body.dart';
import 'package:alumunion_app/features/give/domain/give_models.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

class _FakeSafari extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  final opened = <(String, PreferredLaunchMode)>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add((url, options.mode));
    return true;
  }
}

void main() {
  Future<FakeMemberServer> openGive(
    WidgetTester tester, {
    void Function(FakeMemberServer)? setUp,
  }) async {
    tester.view.physicalSize = const Size(1170, 2760);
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
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('Give')));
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

  Future<FakeMemberServer> openFundraiser(
    WidgetTester tester,
    void Function(FakeMemberServer) setUp,
  ) async {
    final server = await openGive(tester, setUp: setUp);
    await tester.ensureVisible(find.text('Science Lab Fund'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Science Lab Fund'));
    await tester.pumpAndSettle();
    return server;
  }

  testWidgets('a fundraiser thanks the givers who chose to be named', (tester) async {
    await openFundraiser(tester, (s) => s.supporters = ['Kofi Boateng', 'Esi Sarpong']);

    expect(find.byTooltip('Share'), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView).last, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('With thanks to'), findsOneWidget);
    expect(find.text('Esi Sarpong'), findsOneWidget);
    expect(find.text('Kofi Boateng'), findsOneWidget);
  });

  testWidgets('any amount can be typed on the keypad', (tester) async {
    await openFundraiser(tester, (_) {});

    final field = find.textContaining('Tap to enter');
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    await tester.tap(field);
    await tester.pumpAndSettle();
    for (final key in ['1', '2', '5', '0', '.', '5']) {
      await tester.tap(find.text(key).last);
      await tester.pump();
    }
    expect(find.text('GH₵1,250.5'), findsOneWidget);
    await tester.tap(find.text('Use this amount'));
    await tester.pumpAndSettle();

    expect(find.text('Pay GH₵1,250.50'), findsOneWidget);
  });

  testWidgets('a fundraiser that takes no pledges offers none', (tester) async {
    await openFundraiser(tester, (_) {});

    expect(find.text('Pledge to give later'), findsNothing);
  });

  testWidgets('a pledge needs an amount and a date, then shows on the fundraiser', (tester) async {
    final server = await openFundraiser(
      tester,
      (s) => s.fundraiserExtras = {'allowPledges': true, 'takesPledges': true},
    );

    await tester.ensureVisible(find.text('Pledge to give later'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pledge to give later'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Make my pledge'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the amount you plan to give.'), findsOneWidget);
    expect(server.pledges, isEmpty);

    await tester.enterText(find.widgetWithText(TextField, 'Amount').last, '250');
    await tester.tap(find.text('In 3 months'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Make my pledge'));
    await tester.pumpAndSettle();

    expect(server.pledges.single['amount'], 250);
    expect(server.pledges.single['campaignId'], 'f1');
    expect(find.text('You pledged GH₵250.00'), findsOneWidget);
  });

  testWidgets('a pledge can be cancelled, after confirming', (tester) async {
    final server = await openFundraiser(
      tester,
      (s) => s
        ..fundraiserExtras = {'allowPledges': true, 'takesPledges': true}
        ..pledges = [
          {
            'id': 'pl1',
            'campaignId': 'f1',
            'amount': 100,
            'dueDate': '2030-01-01T00:00:00Z',
            'state': 'Pledged',
          },
        ],
    );

    await tester.ensureVisible(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(server.pledges, hasLength(1));

    await tester.tap(find.text('Cancel pledge'));
    await tester.pumpAndSettle();
    expect(server.pledges, isEmpty);
    expect(find.text('Pledge to give later'), findsOneWidget);
  });

  group('once the deadline has passed', () {
    final past = DateTime.now().subtract(const Duration(days: 20)).toUtc().toIso8601String();
    final openPledge = {
      'id': 'pl1',
      'campaignId': 'f1',
      'amount': 300,
      'paid': 100,
      'outstanding': 200,
      'dueDate': '2030-01-01T00:00:00Z',
      'state': 'PartPaid',
    };

    testWidgets('a fundraiser set to keep taking gifts still does', (tester) async {
      await openFundraiser(
        tester,
        (s) => s.fundraiserExtras = {'deadline': past, 'givingAccess': 'Anyone'},
      );

      expect(find.text('Pay GH₵50.00'), findsOneWidget);
    });

    testWidgets('one set to take nothing offers no way to pay or pledge', (tester) async {
      await openFundraiser(
        tester,
        (s) =>
            s.fundraiserExtras = {'deadline': past, 'givingAccess': 'Nobody', 'allowPledges': true},
      );

      expect(find.textContaining('no longer taking payments'), findsOneWidget);
      expect(find.textContaining('Pay GH'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Pledge to give later'), findsNothing);
    });

    testWidgets('one for pledgers only turns away a member who never pledged', (tester) async {
      await openFundraiser(
        tester,
        (s) => s.fundraiserExtras = {'deadline': past, 'givingAccess': 'PledgersOnly'},
      );

      expect(find.textContaining('Only members paying off a pledge'), findsOneWidget);
      expect(find.textContaining('Pay GH'), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('one for pledgers only lets a member pay what is left of their pledge', (
      tester,
    ) async {
      final server = await openFundraiser(
        tester,
        (s) => s
          ..fundraiserExtras = {'deadline': past, 'givingAccess': 'PledgersOnly'}
          ..pledges = [openPledge],
      );

      expect(find.text('Pay off your pledge'), findsOneWidget);
      expect(find.text('Pay GH₵200.00'), findsOneWidget);
      expect(server.payments, isEmpty);
    });
  });

  testWidgets('a pledge-first fundraiser asks for a pledge before any payment', (tester) async {
    await openFundraiser(
      tester,
      (s) => s.fundraiserExtras = {
        'pledgeOnly': true,
        'allowPledges': true,
        'givingAccess': 'PledgersOnly',
        'takesPledges': true,
      },
    );

    expect(find.textContaining('takes pledges first'), findsOneWidget);
    expect(find.text('Make a pledge'), findsOneWidget);
    expect(find.textContaining('Pay GH'), findsNothing);
  });

  testWidgets('giving twice the suggested amount sends that amount and confirms it', (
    tester,
  ) async {
    final server = await openGive(tester);

    await tester.ensureVisible(find.text('Science Lab Fund'));
    await tester.pumpAndSettle();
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

  testWidgets('on an iPhone a gift is paid in Safari, and confirmed on return', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final before = UrlLauncherPlatform.instance;
    final safari = _FakeSafari();
    UrlLauncherPlatform.instance = safari;
    try {
      final server = await openGive(tester)
        ..paymentStatus = 'Pending'
        ..checkoutUrl = 'https://checkout.paystack.com/test';

      await tester.ensureVisible(find.text('Science Lab Fund'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Science Lab Fund'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pay GH₵50.00'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(safari.opened.single.$2, PreferredLaunchMode.externalApplication);
      expect(server.payments.single['callbackUrl'], contains('app-payment'));
      expect(find.text('Finish paying in Safari'), findsOneWidget);
      expect(find.text('Check again'), findsOneWidget);

      server.paymentStatus = 'Success';
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Payment received'), findsOneWidget);
    } finally {
      UrlLauncherPlatform.instance = before;
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('dues go through renewal, and a payment Paystack has not confirmed says so', (
    tester,
  ) async {
    final server = await openGive(tester)
      ..paymentStatus = 'Pending';

    await tester.tap(find.text('2026 Annual Dues'));
    await tester.pumpAndSettle();
    expect(find.text('Tap to enter your own amount'), findsNothing); // dues are a fixed amount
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

  group('dues that can be paid by month or for life', () {
    const prices = {'monthlyAmount': 15, 'lifetimeAmount': 1500};

    Future<FakeMemberServer> openDues(
      WidgetTester tester, [
      Map<String, Object?> options = const {},
    ]) async {
      final server = await openGive(
        tester,
        setUp: (s) => s
          ..paymentStatus = 'Successful'
          ..duesExtras = prices
          ..duesOptions = {...prices, ...options},
      );
      await tester.tap(find.text('2026 Annual Dues'));
      await tester.pumpAndSettle();
      return server;
    }

    testWidgets('start on the full year, and send the plan picked', (tester) async {
      final server = await openDues(tester);
      expect(find.text('Pay GH₵150.00'), findsOneWidget);

      await tester.tap(find.text('Once for life'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pay GH₵1,500.00'));
      await tester.pumpAndSettle();

      expect(server.payments.single['plan'], 'Lifetime');
      expect(server.payments.single['path'], 'contributions/membership/renew');
    });

    testWidgets('start a member who pays monthly on what they owe, and let them add months', (
      tester,
    ) async {
      final server = await openDues(tester, {
        'isPaidUp': false,
        'paidThrough': '2026-02-28T23:59:59Z',
        'unpaidMonths': [3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
        'monthsDueNow': 2,
        'yearAmount': 120,
      });
      expect(find.text('Dues for March to April are due.'), findsOneWidget);
      expect(find.text('Rest of the year'), findsOneWidget);
      expect(find.text('Pay GH₵30.00'), findsOneWidget);

      await tester.ensureVisible(find.byTooltip('One month more'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('One month more'));
      await tester.pumpAndSettle();
      expect(find.text('March to May'), findsOneWidget);
      await tester.tap(find.text('Pay GH₵45.00'));
      await tester.pumpAndSettle();

      expect(server.payments.single['plan'], 'Monthly');
      expect(server.payments.single['months'], 3);
    });

    testWidgets('never charge more for months than for settling the year', (tester) async {
      await openDues(tester, {
        'paidThrough': '2026-01-31T23:59:59Z',
        'unpaidMonths': [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
        'monthsDueNow': 11,
        'yearAmount': 135,
      });
      expect(find.text('Pay GH₵135.00'), findsOneWidget);
      expect(find.text("Settles February to December at the year's price"), findsOneWidget);
    });

    testWidgets('leave nothing to pay once paid for life', (tester) async {
      await openDues(tester, {
        'isLifetime': true,
        'isPaidUp': true,
        'isPaidInFull': true,
        'unpaidMonths': <int>[],
        'monthsDueNow': 0,
        'monthlyAmount': null,
        'yearAmount': null,
        'lifetimeAmount': null,
      });
      expect(find.text('Your dues are paid for life'), findsOneWidget);
      expect(find.textContaining('Pay GH'), findsNothing);
      expect(find.text('Once for life'), findsNothing);
    });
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
    await tester.ensureVisible(find.text('Science Lab Fund'));
    await tester.pumpAndSettle();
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

import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/app/routes.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/core/widgets/confirm.dart';
import 'package:alumunion_app/features/notifications/presentation/notification_link.dart';
import 'package:alumunion_app/features/shell/presentation/app_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

void main() {
  Future<FakeMemberServer> signedIn(
    WidgetTester tester, {
    List<String> disabled = const [],
    void Function(FakeMemberServer)? setUp,
  }) async {
    tester.view.physicalSize = const Size(1170, 2760);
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
    return server;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> openMentorship(WidgetTester tester) async {
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
    await tester.pumpAndSettle();
    await tapText(tester, 'Mentorship');
  }

  Map<String, Object?> approvedProfile() => {
    'id': 'mine',
    'memberId': 'member-a',
    'memberName': 'Ama Mensah',
    'area': 'Environmental compliance and EIA reporting',
    'bio': 'Six years as an environmental officer.',
    'maxMentees': 3,
    'currentMenteeCount': 1,
    'status': 'Approved',
    'createdAt': '2026-10-01T09:00:00Z',
  };

  testWidgets('More lists Mentorship only when the institution has it', (tester) async {
    await signedIn(tester, disabled: ['Mentorship']);
    await tester.tap(find.descendant(of: find.byType(AppTabBar), matching: find.text('More')));
    await tester.pumpAndSettle();
    expect(find.text('Mentorship'), findsNothing);
  });

  testWidgets('finds mentors with a free place and searches them', (tester) async {
    final server = await signedIn(tester);
    await openMentorship(tester);
    expect(find.text('Emmanuel Eshun'), findsOneWidget);
    expect(find.text('Mine planning and ventilation'), findsOneWidget);
    expect(find.text('2 of 3 places left'), findsOneWidget);
    // Afia already mentors Ama.
    expect(find.text('Your mentor'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'gis');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Ruth Cudjoe'), findsOneWidget);
    expect(find.text('Emmanuel Eshun'), findsNothing);
    expect(server.adapter.requests.last.queryParameters['search'], 'gis');
  });

  testWidgets('asks a mentor and follows the request', (tester) async {
    final server = await signedIn(tester);
    await openMentorship(tester);
    await tapText(tester, 'Ask Emmanuel to mentor you');
    expect(find.text('Send request'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'What would you like help with?'),
      'Moving into mine planning',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'A note to introduce yourself (optional)'),
      'I am a graduate engineer on a surface mine.',
    );
    await tapText(tester, 'Send request');

    expect(server.mentorshipRequests.first['area'], 'Moving into mine planning');
    expect(
      server.mentorshipRequests.first['message'],
      'I am a graduate engineer on a surface mine.',
    );
    // It moves to My requests, where the new request waits.
    expect(find.text('Waiting'), findsOneWidget);
    expect(find.textContaining('Waiting for Emmanuel'), findsOneWidget);
  });

  testWidgets('an accepted request shows the mentor contact', (tester) async {
    await signedIn(tester);
    await openMentorship(tester);
    await tapText(tester, 'Requests you sent');
    expect(find.text('Afia Mensah'), findsOneWidget);
    expect(find.text('Accepted'), findsOneWidget);
    expect(find.text('+233 24 655 0192'), findsOneWidget);
    expect(find.text('LinkedIn'), findsOneWidget);
  });

  testWidgets('applies to mentor and shows the review', (tester) async {
    final server = await signedIn(tester);
    await openMentorship(tester);
    await tapText(tester, 'Mentoring');
    await tapText(tester, 'Become a mentor');

    await tapText(tester, 'Send for review');
    expect(find.text('Say what you can help with, in a few words'), findsOneWidget);
    expect(server.myMentorProfile, isNull);

    await tester.enterText(
      find.widgetWithText(TextField, 'Area you can help with'),
      'Environmental compliance',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'LinkedIn profile (optional)'),
      'linkedin.com/in/ama-mensah',
    );
    await tapText(tester, 'Send for review');

    expect(server.myMentorProfile!['area'], 'Environmental compliance');
    expect(server.myMentorProfile!['maxMentees'], 3);
    expect(server.myMentorProfile!['contactLinkedInUrl'], 'https://linkedin.com/in/ama-mensah');
    expect(find.text('In review'), findsOneWidget);
  });

  testWidgets('a declined application can be sent again', (tester) async {
    final server = await signedIn(
      tester,
      setUp: (s) => s.myMentorProfile = {...approvedProfile(), 'status': 'Rejected'},
    );
    await openMentorship(tester);
    await tapText(tester, 'Mentoring');
    expect(find.text('Not approved'), findsOneWidget);
    await tapText(tester, 'Update and resubmit');
    expect(find.text('Environmental compliance and EIA reporting'), findsOneWidget);
    await tapText(tester, 'Send again');
    expect(server.myMentorProfile!['status'], 'Pending');
  });

  testWidgets('a mentor accepts a waiting request', (tester) async {
    final server = await signedIn(tester, setUp: (s) => s.myMentorProfile = approvedProfile());
    await openMentorship(tester);
    // The tab counts the waiting request.
    expect(find.descendant(of: find.byType(TabBar), matching: find.text('1')), findsOneWidget);
    await tapText(tester, 'Mentoring');
    expect(find.text('Live'), findsOneWidget);
    expect(find.text('Esi Sarpong'), findsOneWidget);
    await tapText(tester, 'Accept');
    expect(find.text('Accept Esi as a mentee?'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(ConfirmCard), matching: find.text('Accept')));
    await tester.pumpAndSettle();

    expect(server.incomingMentorship.first['status'], 'Accepted');
    expect(
      find.text('2 of 3 places taken. Members can find you and ask for help.'),
      findsOneWidget,
    );
  });

  testWidgets('a mentor declines a waiting request', (tester) async {
    final server = await signedIn(tester, setUp: (s) => s.myMentorProfile = approvedProfile());
    await openMentorship(tester);
    await tapText(tester, 'Mentoring');
    await tapText(tester, 'Decline');
    await tester.tap(find.widgetWithText(FilledButton, 'Decline'));
    await tester.pumpAndSettle();
    expect(server.incomingMentorship.first['status'], 'Rejected');
    expect(find.text('Declined'), findsOneWidget);
  });

  test('mentorship notifications open Mentorship', () {
    expect(appRouteFor('https://demo.example.com/mentorship'), Routes.mentorship);
  });
}

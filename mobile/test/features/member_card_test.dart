import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/features/member_card/member_card_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../fake_member_api.dart';
import '../helpers.dart';

void main() {
  Future<void> open(WidgetTester tester, Future<String> Function() token) async {
    tester.view.physicalSize = const Size(1206, 2622);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            InMemorySessionStore(SessionState(sessions: [session('a')], currentInstitutionId: 'a')),
          ),
          memberCardTokenProvider.overrideWith((ref) => token()),
          phoneTiltProvider.overrideWith((ref) => Stream.value(Offset.zero)),
          FakeMemberServer().override,
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show my member card'));
    await tester.pumpAndSettle();
  }

  testWidgets('Home opens the member card, with a code to scan', (tester) async {
    await open(tester, () async => 'a-signed-code');

    expect(find.text('Member card'), findsOneWidget);
    expect(find.bySemanticsLabel('QR code for your membership'), findsOneWidget);
  });

  testWidgets('when the code cannot be fetched, the card says so and offers a retry', (
    tester,
  ) async {
    await open(tester, () async => throw Exception('offline'));

    expect(find.text("Your code couldn't load"), findsOneWidget);
  });
}

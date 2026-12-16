import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/features/directory/domain/directory_models.dart';
import 'package:alumunion_app/features/directory/presentation/suggestion_cards.dart';
import 'package:alumunion_app/features/introductions/domain/introduction_models.dart';
import 'package:alumunion_app/features/introductions/presentation/introductions_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../fake_member_api.dart';
import '../helpers.dart';

void main() {
  const suggestion = DirectorySuggestion(
    member: DirectoryMember(id: 'm9', firstName: 'Esi', lastName: 'Sarpong', jobTitle: 'Engineer'),
    reasons: ['In Accra Chapter'],
  );

  Future<void> show(WidgetTester tester, IntroStateKind kind) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            InMemorySessionStore(SessionState(sessions: [session('a')], currentInstitutionId: 'a')),
          ),
          FakeMemberServer().override,
          introStateProvider('m9').overrideWith((ref) async => IntroState(state: kind)),
        ],
        child: const MaterialApp(
          home: Scaffold(body: SuggestionCards(suggestions: [suggestion])),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a card says who they are, why they are suggested, and offers to connect', (
    tester,
  ) async {
    await show(tester, IntroStateKind.none);

    expect(find.text('Esi Sarpong'), findsOneWidget);
    expect(find.text('In Accra Chapter'), findsOneWidget);
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(find.text('Ask Esi for an introduction'), findsOneWidget);
  });

  testWidgets('someone already asked shows as requested', (tester) async {
    await show(tester, IntroStateKind.pending);
    expect(find.text('Requested'), findsOneWidget);
    expect(find.text('Connect'), findsNothing);
  });

  testWidgets('someone already connected offers to message', (tester) async {
    await show(tester, IntroStateKind.connected);
    expect(find.text('Message'), findsOneWidget);
  });
}

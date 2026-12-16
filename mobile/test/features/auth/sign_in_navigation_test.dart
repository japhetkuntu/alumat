import 'package:alumunion_app/app/app.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/features/auth/data/auth_repository.dart';
import 'package:alumunion_app/features/auth/domain/sign_in_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../fake_member_api.dart';
import '../../helpers.dart';

class MockAuthRepository extends Mock implements AuthRepository;

SignInAccount account(String id) => SignInAccount(
  institutionId: id,
  slug: 'slug-$id',
  name: 'Institution $id',
  status: AccountStatus.active,
);

/// The whole email-code sign-in through the real router: the screens push each other, then the
/// session changes under them, which is where navigation has broken before.
void main() {
  late MockAuthRepository auth;

  setUpAll(() {
    registerFallbackValue(const VerifiedEmail(accounts: [], ticket: 't'));
    registerFallbackValue(account('x'));
  });

  setUp(() {
    auth = MockAuthRepository();
    when(() => auth.requestCode(any())).thenAnswer((_) async {});
  });

  Future<void> pumpApp(WidgetTester tester, [SessionState saved = const SessionState()]) async {
    tester.view.physicalSize = const Size(1170, 2760);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(InMemorySessionStore(saved)),
          authRepositoryProvider.overrideWithValue(auth),
          FakeMemberServer().override,
        ],
        child: const AlumUnionApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> emailAndCode(WidgetTester tester) async {
    await tester.tap(find.text('Continue with email'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ama@example.test');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();
  }

  testWidgets('one account: the code signs straight in and lands on home', (tester) async {
    final only = account('a');
    when(() => auth.verifyCode(any(), any()))
        .thenAnswer((_) async => VerifiedEmail(accounts: [only], ticket: 't'));
    when(() => auth.choose(any(), any())).thenAnswer((_) async => SignedIn(session('a')));

    await pumpApp(tester);
    await emailAndCode(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('Welcome back, Ama'), findsOneWidget);
  });

  testWidgets('several accounts: choosing one lands on home', (tester) async {
    when(
      () => auth.verifyCode(any(), any()),
    ).thenAnswer((_) async => VerifiedEmail(accounts: [account('a'), account('b')], ticket: 't'));
    when(() => auth.choose(any(), any())).thenAnswer((_) async => SignedIn(session('b')));

    await pumpApp(tester);
    await emailAndCode(tester);
    expect(find.text('Choose a community'), findsOneWidget);

    await tester.tap(find.text('Institution b'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Welcome back, Ama'), findsOneWidget);
  });

  testWidgets('adding a community from More signs in and lands on home', (tester) async {
    when(
      () => auth.verifyCode(any(), any()),
    ).thenAnswer((_) async => VerifiedEmail(accounts: [account('a'), account('b')], ticket: 't'));
    when(() => auth.choose(any(), any())).thenAnswer((_) async => SignedIn(session('b')));

    await pumpApp(tester, SessionState(sessions: [session('a')], currentInstitutionId: 'a'));
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Add another community'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Add another community'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add another community'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Institution b'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Institution b'), findsWidgets);
  });
}

import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:alumunion_app/features/auth/data/auth_repository.dart';
import 'package:alumunion_app/features/auth/data/social_auth.dart';
import 'package:alumunion_app/features/auth/domain/sign_in_models.dart';
import 'package:alumunion_app/features/auth/presentation/email_sign_in_flow.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers.dart';

class MockAuthRepository extends Mock implements AuthRepository;

SignInAccount account(String id, {AccountStatus status = AccountStatus.active}) =>
    SignInAccount(institutionId: id, slug: 'slug-$id', name: 'Institution $id', status: status);

void main() {
  late MockAuthRepository auth;
  late ProviderContainer container;

  setUpAll(() {
    registerFallbackValue(
      const SocialCredential(provider: SocialProvider.google, idToken: 't', email: 'e'),
    );
    registerFallbackValue(const VerifiedEmail(accounts: [], ticket: 't'));
    registerFallbackValue(account('x'));
  });

  setUp(() async {
    auth = MockAuthRepository();
    container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        sessionStoreProvider.overrideWithValue(InMemorySessionStore()),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.future);
    when(() => auth.requestCode(any())).thenAnswer((_) async {});
  });

  EmailSignInFlow flow() => container.read(emailSignInFlowProvider.notifier);

  test('the email is trimmed and lower-cased before the code is sent', () async {
    await flow().sendCode('  Ama@Example.TEST ');
    verify(() => auth.requestCode('ama@example.test')).called(1);
    expect(container.read(emailSignInFlowProvider).email, 'ama@example.test');
  });

  test('with one account, verifying signs straight in', () async {
    final only = account('a');
    final verified = VerifiedEmail(accounts: [only], ticket: 't');
    when(() => auth.verifyCode(any(), any())).thenAnswer((_) async => verified);
    when(() => auth.choose(verified, only)).thenAnswer((_) async => SignedIn(session('a')));

    await flow().sendCode('ama@example.test');
    final choice = await flow().verify(' 123456 ');

    verify(() => auth.verifyCode('ama@example.test', '123456')).called(1);
    expect(choice, isA<SignedIn>());
    expect(container.read(sessionControllerProvider).requireValue.current?.institution.id, 'a');
    expect(container.read(emailSignInFlowProvider).email, isEmpty, reason: 'flow resets');
  });

  test('with several accounts, verifying asks the member to choose', () async {
    final verified = VerifiedEmail(accounts: [account('a'), account('b')], ticket: 't');
    when(() => auth.verifyCode(any(), any())).thenAnswer((_) async => verified);

    await flow().sendCode('ama@example.test');
    final choice = await flow().verify('123456');

    expect(choice, isNull);
    expect(container.read(emailSignInFlowProvider).verified, verified);
    verifyNever(() => auth.choose(any(), any()));
  });

  test('choosing an account awaiting approval does not sign in', () async {
    final pending = account('b', status: AccountStatus.pending);
    final verified = VerifiedEmail(accounts: [account('a'), pending], ticket: 't');
    when(() => auth.verifyCode(any(), any())).thenAnswer((_) async => verified);
    when(() => auth.choose(verified, pending))
        .thenAnswer((_) async => AwaitingApproval(pending.institution));

    await flow().sendCode('ama@example.test');
    await flow().verify('123456');
    final choice = await flow().choose(pending);

    expect(choice, isA<AwaitingApproval>());
    expect(container.read(sessionControllerProvider).requireValue.isSignedIn, isFalse);
  });

  const google = SocialCredential(
    provider: SocialProvider.google,
    idToken: 'id-token',
    email: 'ama@example.test',
  );

  test('Google with one account signs straight in, without a code', () async {
    final only = account('a');
    final verified = VerifiedEmail(accounts: [only], ticket: 't');
    when(() => auth.verifySocial(google)).thenAnswer((_) async => verified);
    when(() => auth.choose(verified, only)).thenAnswer((_) async => SignedIn(session('a')));

    final choice = await flow().continueWith(google);

    expect(choice, isA<SignedIn>());
    verifyNever(() => auth.requestCode(any()));
    expect(container.read(sessionControllerProvider).requireValue.current?.institution.id, 'a');
  });

  test('Google with several accounts, or none, goes to the accounts screen', () async {
    for (final accounts in [
      [account('a'), account('b')],
      <SignInAccount>[],
    ]) {
      final verified = VerifiedEmail(accounts: accounts, ticket: 't');
      when(() => auth.verifySocial(google)).thenAnswer((_) async => verified);

      expect(await flow().continueWith(google), isNull);
      expect(container.read(emailSignInFlowProvider).email, 'ama@example.test');
      expect(container.read(emailSignInFlowProvider).verified, verified);
    }
    verifyNever(() => auth.choose(any(), any()));
  });
}

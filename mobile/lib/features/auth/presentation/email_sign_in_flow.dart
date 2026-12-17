import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:alumunion_app/features/auth/data/auth_repository.dart';
import 'package:alumunion_app/features/auth/data/social_auth.dart';
import 'package:alumunion_app/features/auth/domain/sign_in_models.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'email_sign_in_flow.freezed.dart';
part 'email_sign_in_flow.g.dart';

@freezed
abstract class EmailSignInState with _$EmailSignInState {
  const factory EmailSignInState({@Default('') String email, VerifiedEmail? verified}) =
      _EmailSignInState;
}

/// The email-first sign-in, across its screens: email, code, choice of account. Kept alive while
/// the flow runs so going back keeps what was entered.
@Riverpod(keepAlive: true)
class EmailSignInFlow extends _$EmailSignInFlow {
  @override
  EmailSignInState build() => const EmailSignInState();

  AuthRepository get _auth => ref.read(authRepositoryProvider);

  Future<void> sendCode(String email) async {
    final normalized = email.trim().toLowerCase();
    await _auth.requestCode(normalized);
    state = EmailSignInState(email: normalized);
  }

  Future<void> resendCode() => _auth.requestCode(state.email);

  /// Checks the code. With exactly one active account, signs straight in to it.
  Future<AccountChoice?> verify(String code) async {
    final verified = await _auth.verifyCode(state.email, code.trim());
    state = state.copyWith(verified: verified);
    if (verified.accounts.length == 1) return await choose(verified.accounts.single);
    return null;
  }

  /// The same as [verify], for someone who continued with Apple or Google instead.
  Future<AccountChoice?> continueWith(SocialCredential credential) async {
    final verified = await _auth.verifySocial(credential);
    state = EmailSignInState(email: credential.email, verified: verified);
    if (verified.accounts.length == 1) return await choose(verified.accounts.single);
    return null;
  }

  Future<AccountChoice> choose(SignInAccount account) async {
    final verified = state.verified;
    if (verified == null) throw StateError('choose() before verify()');
    final choice = await _auth.choose(verified, account);
    if (choice is SignedIn) {
      await ref.read(sessionControllerProvider.notifier).signedIn(choice.session);
      reset();
    }
    return choice;
  }

  void reset() => state = const EmailSignInState();
}

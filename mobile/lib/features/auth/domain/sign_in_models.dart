import 'package:alumunion_app/core/session/session.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'sign_in_models.freezed.dart';
part 'sign_in_models.g.dart';

enum AccountStatus {
  @JsonValue('Active')
  active,
  @JsonValue('Pending')
  pending,
}

/// One of the verified email's accounts. Each institution's account is separate.
@freezed
abstract class SignInAccount with _$SignInAccount {
  const factory SignInAccount({
    required String institutionId,
    required String slug,
    required String name,
    required AccountStatus status,
    String? logoUrl,
    String? primaryColorHex,
  }) = _SignInAccount;

  const SignInAccount._();

  factory SignInAccount.fromJson(Map<String, dynamic> json) => _$SignInAccountFromJson(json);

  InstitutionSummary get institution => InstitutionSummary(
    id: institutionId,
    slug: slug,
    name: name,
    logoUrl: logoUrl,
    primaryColorHex: primaryColorHex,
  );
}

@freezed
abstract class VerifiedEmail with _$VerifiedEmail {
  const factory VerifiedEmail({required List<SignInAccount> accounts, required String ticket}) =
      _VerifiedEmail;

  factory VerifiedEmail.fromJson(Map<String, dynamic> json) => _$VerifiedEmailFromJson(json);
}

/// What picking an account led to.
sealed class AccountChoice {
  const AccountChoice();
}

final class SignedIn extends AccountChoice {
  const SignedIn(this.session);
  final Session session;
}

final class AwaitingApproval extends AccountChoice {
  const AwaitingApproval(this.institution);
  final InstitutionSummary institution;
}

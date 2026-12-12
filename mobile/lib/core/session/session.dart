import 'package:freezed_annotation/freezed_annotation.dart';

part 'session.freezed.dart';
part 'session.g.dart';

/// The institution an account belongs to, as the member sees it: by name and logo, never by slug.
@freezed
abstract class InstitutionSummary with _$InstitutionSummary {
  const factory InstitutionSummary({
    required String id,
    required String slug,
    required String name,
    String? logoUrl,
    String? primaryColorHex,
  }) = _InstitutionSummary;

  factory InstitutionSummary.fromJson(Map<String, dynamic> json) =>
      _$InstitutionSummaryFromJson(json);
}

@freezed
abstract class AuthTokens with _$AuthTokens {
  const factory AuthTokens({required String accessToken, required String refreshToken}) =
      _AuthTokens;

  factory AuthTokens.fromJson(Map<String, dynamic> json) => _$AuthTokensFromJson(json);
}

@freezed
abstract class SessionMember with _$SessionMember {
  const factory SessionMember({
    required String id,
    required String email,
    required String firstName,
    required String lastName,
    String? profilePictureUrl,
  }) = _SessionMember;

  factory SessionMember.fromJson(Map<String, dynamic> json) => _$SessionMemberFromJson(json);
}

/// A signed-in account at one institution. Accounts are separate per institution, so a member in
/// two institutions has two sessions, each with its own tokens.
@freezed
abstract class Session with _$Session {
  const factory Session({
    required InstitutionSummary institution,
    required SessionMember member,
    required AuthTokens tokens,
  }) = _Session;

  factory Session.fromJson(Map<String, dynamic> json) => _$SessionFromJson(json);
}

/// Every saved session, and which one the app is showing.
@freezed
abstract class SessionState with _$SessionState {
  const factory SessionState({
    @Default(<Session>[]) List<Session> sessions,
    String? currentInstitutionId,

    /// The institution last signed in to, kept after signing out so the welcome screen can offer
    /// password sign-in there (the password belongs to that institution's account).
    InstitutionSummary? lastInstitution,
  }) = _SessionState;

  const SessionState._();

  Session? get current {
    for (final s in sessions) {
      if (s.institution.id == currentInstitutionId) return s;
    }
    return null;
  }

  bool get isSignedIn => current != null;

  List<Session> get others =>
      sessions.where((s) => s.institution.id != currentInstitutionId).toList();
}

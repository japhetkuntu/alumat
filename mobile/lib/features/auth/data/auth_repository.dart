import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/api_clients.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/features/auth/data/social_auth.dart';
import 'package:alumunion_app/features/auth/domain/sign_in_models.dart';
import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'auth_repository.g.dart';

/// Signing in. Before an institution is known the app talks to the platform (email code, then a
/// choice of account); after that, to the chosen institution's own address.
class AuthRepository {
  AuthRepository({required this.platform, required this.institutionClient});

  /// For calls not tied to an institution.
  final Dio platform;

  /// A client for one institution's own address.
  final Dio Function(String slug) institutionClient;

  Future<void> requestCode(String email) =>
      apiCallVoid(() => platform.post<dynamic>('app/sign-in/code', data: {'email': email}));

  Future<VerifiedEmail> verifyCode(String email, String code) => apiCall(
    () => platform.post<dynamic>('app/sign-in/verify', data: {'email': email, 'code': code}),
    (data) => VerifiedEmail.fromJson(asMap(data)),
  );

  /// As [verifyCode], with Apple or Google proving the email in place of a code.
  Future<VerifiedEmail> verifySocial(SocialCredential credential) => apiCall(
    () => switch (credential.provider) {
      SocialProvider.apple => platform.post<dynamic>('app/sign-in/apple', data: credential.proof),
      SocialProvider.google => platform.post<dynamic>('app/sign-in/google', data: credential.proof),
    },
    (data) => VerifiedEmail.fromJson(asMap(data)),
  );

  /// Picks one account. For an active one this finishes signing in to it.
  Future<AccountChoice> choose(VerifiedEmail verified, SignInAccount account) async {
    final result = await apiCall(
      () => platform.post<dynamic>(
        'app/sign-in/select',
        data: {'ticket': verified.ticket, 'institutionId': account.institutionId},
      ),
      asMap,
    );
    final code = result['code'] as String?;
    if (result['status'] != 'Active' || code == null) {
      return AwaitingApproval(account.institution);
    }
    final session = await apiCall(
      () =>
          institutionClient(account.slug)
              .post<dynamic>('auth/switch/exchange', data: {'code': code}),
      (data) => sessionFrom(account.institution, data),
    );
    return SignedIn(session);
  }

  /// Password sign-in, once the institution is known. Checks that institution's account only.
  Future<Session> signInWithPassword(
    InstitutionSummary institution,
    String email,
    String password,
  ) => apiCall(
    () =>
        institutionClient(institution.slug)
            .post<dynamic>('auth/login', data: {'email': email, 'password': password}),
    (data) => sessionFrom(institution, data),
  );

  /// A session from the API's `{user, tokens}` answer.
  static Session sessionFrom(InstitutionSummary institution, Object? data) {
    final body = asMap(data);
    final user = asMap(body['user']);
    final tokens = asMap(body['tokens']);
    return Session(
      institution: institution,
      member: SessionMember(
        id: user['id'] as String,
        email: user['email'] as String,
        firstName: user['firstName'] as String? ?? '',
        lastName: user['lastName'] as String? ?? '',
        profilePictureUrl: user['profilePictureUrl'] as String?,
      ),
      tokens: AuthTokens(
        accessToken: tokens['accessToken'] as String,
        refreshToken: tokens['refreshToken'] as String,
      ),
    );
  }
}

// Kept alive: a sign-in spans several awaits, and an auto-disposed provider's Ref would be gone
// by the time the second request needs it.
@Riverpod(keepAlive: true)
AuthRepository authRepository(Ref ref) => AuthRepository(
  platform: ref.watch(platformClientProvider),
  institutionClient: (slug) => ref.read(institutionPublicClientProvider(slug)),
);

import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/api_clients.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/features/auth/data/auth_repository.dart';
import 'package:alumunion_app/features/auth/data/social_auth.dart';
import 'package:alumunion_app/features/join/domain/join_models.dart';
import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'join_repository.g.dart';

/// Signing up to one institution, and resetting a password there. Every call goes to that
/// institution's own address, before the member has a session.
class JoinRepository {
  JoinRepository(this._client);

  final Dio Function(String slug) _client;

  /// What [slug]'s sign-up asks for. A partner [onboardingToken] is checked first; a link that
  /// can't be used stops here with the reason.
  Future<SignUpForm> form(String slug, {String? onboardingToken}) async {
    final api = _client(slug);
    String? linkStudentId;
    if (onboardingToken != null) {
      final link = await apiCall(
        () => api.get<dynamic>('public/onboarding-link/${Uri.encodeComponent(onboardingToken)}'),
        OnboardingLinkState.fromJson,
      );
      if (!link.isValid) throw OnboardingLinkProblem(link.problem);
      linkStudentId = link.studentId;
    }
    final (theme, years, departments) = await (
      apiCall(() => api.get<dynamic>('public/institution/theme'), (d) => d),
      // Optional lists: without them the form falls back to plain years and no department.
      _list(api.get<dynamic>('batches'), (j) => YearChoice(j['year'] as int, _yearLabel(j))),
      _list(
        api.get<dynamic>('departments'),
        (j) => DepartmentChoice(j['id'] as String, j['name'] as String),
      ),
    ).wait;
    return SignUpForm.fromTheme(
      theme,
      years: years,
      departments: departments,
      linkStudentId: linkStudentId,
    );
  }

  /// Who [slug] is, by name and logo, from its public theme.
  Future<InstitutionSummary> institution(String slug) => apiCall(
    () => _client(slug).get<dynamic>('public/institution/theme'),
    (d) => SignUpForm.fromTheme(d).institution,
  );

  static String _yearLabel(Map<String, dynamic> j) {
    final name = j['name'] as String? ?? '';
    final year = '${j['year']}';
    // The year always shows, so a member who forgot their batch's name still finds it.
    return name.isEmpty ? year : (name.contains(year) ? name : '$name ($year)');
  }

  /// A list the form can do without: empty when it fails. Takes the request itself, so the API contract check
  /// (tool/api_contract.dart) sees its path.
  static Future<List<T>> _list<T>(
    Future<Response<dynamic>> request,
    T Function(Map<String, dynamic>) read,
  ) async {
    try {
      return await apiCall(
        () => request,
        (d) => [for (final e in d as List<dynamic>? ?? const []) read(asMap(e))],
      );
    } on Object {
      return const [];
    }
  }

  /// Sends the details; the server emails a 6-digit code.
  Future<void> register(String slug, SignUpDetails d, SignUpLink link) => apiCallVoid(
    () => _client(slug).post<dynamic>(
      'auth/register',
      data: {
        'firstName': d.firstName,
        'lastName': d.lastName,
        'email': d.email,
        'phone': d.phone,
        'password': d.password,
        'studentId': d.studentId,
        'graduationYear': d.graduationYear,
        'departmentId': d.departmentId,
        'program': d.program,
        'customFields': d.answers,
        ..._consentAndLink(link),
      },
    ),
  );

  Future<void> resendCode(String slug, String email) =>
      apiCallVoid(() => _client(slug).post<dynamic>('auth/resend-otp', data: {'email': email}));

  /// Checks the code. The account exists from here on, approved or waiting for review.
  Future<SignUpResult> verify(InstitutionSummary institution, String email, String code) => apiCall(
    () =>
        _client(institution.slug)
            .post<dynamic>('auth/verify-otp', data: {'email': email, 'otp': code}),
    (data) => _result(institution, data),
  );

  /// Signs up with Apple or Google: no password and no emailed code, since they have already
  /// proved the email, which the server reads from their token.
  Future<SignUpResult> registerWith(
    SocialCredential credential,
    InstitutionSummary institution,
    SignUpDetails d,
    SignUpLink link,
  ) {
    final api = _client(institution.slug);
    final data = {
      ...credential.proof,
      'phone': d.phone,
      'studentId': d.studentId,
      'graduationYear': d.graduationYear,
      'departmentId': d.departmentId,
      'program': d.program,
      'customFields': d.answers,
      ..._consentAndLink(link),
    };
    return apiCall(
      () => switch (credential.provider) {
        SocialProvider.apple => api.post<dynamic>(
          'auth/apple-register',
          // Apple's token has no name in it, so this one carries it.
          data: {...data, 'firstName': d.firstName, 'lastName': d.lastName},
        ),
        SocialProvider.google => api.post<dynamic>('auth/google-register', data: data),
      },
      (response) => _result(institution, response),
    );
  }

  static SignUpResult _result(InstitutionSummary institution, Object? data) {
    final body = asMap(data);
    final session = body['session'];
    if (session == null) {
      return body['approved'] == true ? const ApprovedSignInNeeded() : const AwaitingReview();
    }
    // Sessions are saved by institution id; an older server doesn't send it.
    if (institution.id.isEmpty) return const ApprovedSignInNeeded();
    return SignedUp(AuthRepository.sessionFrom(institution, session));
  }

  static Map<String, Object?> _consentAndLink(SignUpLink link) => {
    'acceptedTerms': true,
    if (link.onboardingToken != null) 'onboardingToken': link.onboardingToken,
    if (link.referralCode != null) ...{
      'referralCode': link.referralCode,
      if (link.communityId != null) 'communityId': link.communityId,
      if (link.channel != null) 'channel': link.channel,
    },
  };

  /// Emails a link to reset the password of this institution's account, if there is one.
  Future<void> forgotPassword(String slug, String email) => apiCallVoid(
    () => _client(slug).post<dynamic>('auth/forgot-password', data: {'email': email}),
  );

  Future<void> resetPassword(
    String slug, {
    required String email,
    required String token,
    required String newPassword,
  }) => apiCallVoid(
    () => _client(slug).post<dynamic>(
      'auth/reset-password',
      data: {'email': email, 'token': token, 'newPassword': newPassword},
    ),
  );
}

/// A partner onboarding link that can't be used, with the reason to show.
class OnboardingLinkProblem implements Exception {
  const OnboardingLinkProblem(this.message);

  final String message;
}

@Riverpod(keepAlive: true)
JoinRepository joinRepository(Ref ref) =>
    JoinRepository((slug) => ref.read(institutionPublicClientProvider(slug)));

/// The sign-up form for a link.
@riverpod
Future<SignUpForm> signUpForm(Ref ref, String slug, String? onboardingToken) =>
    ref.watch(joinRepositoryProvider).form(slug, onboardingToken: onboardingToken);

/// Who an institution is, before signing in to it.
@riverpod
Future<InstitutionSummary> publicInstitution(Ref ref, String slug) =>
    ref.watch(joinRepositoryProvider).institution(slug);

import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/session/session.dart';

/// What an institution's sign-up link carries, as the web's `/register` reads it.
class SignUpLink {
  const SignUpLink({
    required this.slug,
    this.referralCode,
    this.communityId,
    this.channel,
    this.onboardingToken,
  });

  final String slug;

  /// The member who shared the link (`ref`).
  final String? referralCode;

  /// A group the member was invited into (`community`), and where it was shared (`src`).
  final String? communityId;
  final String? channel;

  /// A partner onboarding link (`ob`): it fixes the student ID and approves on registering.
  final String? onboardingToken;
}

/// Whether a community asks for a graduation year at all, and if so whether it is required.
enum YearMode { off, optional, required }

/// One of the community's own sign-up questions.
class SignUpQuestion {
  const SignUpQuestion({
    required this.id,
    required this.label,
    required this.required,
    this.options = const [],
  });

  factory SignUpQuestion.fromJson(Map<String, dynamic> json) => SignUpQuestion(
    id: json['id'] as String,
    label: json['label'] as String? ?? '',
    required: json['required'] as bool? ?? false,
    options: [
      if (json['type'] == 'select')
        ...(json['options'] as List<dynamic>? ?? const []).cast<String>(),
    ],
  );

  final String id;
  final String label;
  final bool required;

  /// The choices, for a pick-one question. Empty means free text.
  final List<String> options;
}

/// A year group to pick, as the institution names it ("Batch of 2020").
class YearChoice {
  const YearChoice(this.year, this.label);

  final int year;
  final String label;
}

/// A department to pick.
class DepartmentChoice {
  const DepartmentChoice(this.id, this.name);

  final String id;
  final String name;
}

/// What a community's sign-up asks for, from its public theme.
class SignUpForm {
  const SignUpForm({
    required this.institution,
    this.requireStudentId = true,
    this.collectMemberId = true,
    this.yearMode = YearMode.required,
    this.programs,
    this.questions = const [],
    this.years = const [],
    this.departments = const [],
    this.linkStudentId,
  });

  /// Reads the theme. [years] and [departments] come from their own lists.
  factory SignUpForm.fromTheme(
    Object? data, {
    List<YearChoice> years = const [],
    List<DepartmentChoice> departments = const [],
    String? linkStudentId,
  }) {
    final json = asMap(data);
    final type = json['organizationType'] as String? ?? 'Alumni';
    final mode =
        json['graduationYearMode'] as String? ?? (type == 'Community' ? 'Off' : 'Required');
    return SignUpForm(
      institution: InstitutionSummary(
        id: json['institutionId'] as String? ?? '',
        slug: json['slug'] as String,
        name: json['displayName'] as String? ?? json['portalName'] as String? ?? '',
        logoUrl: json['logoUrl'] as String?,
        primaryColorHex: json['primaryColorHex'] as String?,
      ),
      requireStudentId: json['requireStudentId'] as bool? ?? true,
      collectMemberId: json['collectMemberId'] as bool? ?? true,
      yearMode: switch (mode) {
        'Off' => YearMode.off,
        'Optional' => YearMode.optional,
        _ => YearMode.required,
      },
      programs: json['programOfStudyEnabled'] == true
          ? (json['programsOfStudy'] as List<dynamic>? ?? const []).cast<String>()
          : null,
      questions: [
        for (final q in json['registrationFields'] as List<dynamic>? ?? const [])
          SignUpQuestion.fromJson(asMap(q)),
      ],
      years: years,
      departments: departments,
      linkStudentId: linkStudentId,
    );
  }

  final InstitutionSummary institution;
  final bool requireStudentId;
  final bool collectMemberId;
  final YearMode yearMode;

  /// The programmes to pick from, or null when the community doesn't ask. An empty list means
  /// the member types their own.
  final List<String>? programs;
  final List<SignUpQuestion> questions;

  /// The institution's own year groups. Empty means any year from 1952 to now.
  final List<YearChoice> years;
  final List<DepartmentChoice> departments;

  /// The student ID a partner link fixes, when the sign-up came through one.
  final String? linkStudentId;

  /// Nothing to ask about membership at all, so that step is left out, as on the web.
  bool get skipsMembership => yearMode == YearMode.off && !collectMemberId && questions.isEmpty;

  /// Whether the member types a student ID: asked, and not already fixed by a partner link.
  bool get asksStudentId => collectMemberId && !skipsMembership && linkStudentId == null;

  bool get studentIdRequired => requireStudentId && asksStudentId;

  /// The years to offer, newest first.
  List<YearChoice> get yearChoices => years.isNotEmpty
      ? years
      : [for (var y = DateTime.now().year; y >= 1952; y--) YearChoice(y, '$y')];
}

/// What the member typed, as `auth/register` takes it.
class SignUpDetails {
  const SignUpDetails({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    required this.password,
    this.studentId,
    this.graduationYear,
    this.departmentId,
    this.program,
    this.answers = const {},
  });

  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String password;
  final String? studentId;
  final int? graduationYear;
  final String? departmentId;
  final String? program;
  final Map<String, String> answers;
}

/// How sign-up ended once the email was verified.
sealed class SignUpResult {
  const SignUpResult();
}

/// Approved straight away, and signed in.
final class SignedUp extends SignUpResult {
  const SignedUp(this.session);

  final Session session;
}

/// Approved, but the app could not save the sign-in (an older server). The member signs in.
final class ApprovedSignInNeeded extends SignUpResult {
  const ApprovedSignInNeeded();
}

/// Waiting for the institution to approve.
final class AwaitingReview extends SignUpResult {
  const AwaitingReview();
}

/// The state of a partner onboarding link: valid, expired, used, replaced or notfound.
class OnboardingLinkState {
  const OnboardingLinkState({required this.state, this.studentId, this.portalName});

  factory OnboardingLinkState.fromJson(Object? data) {
    final json = asMap(data);
    return OnboardingLinkState(
      state: json['state'] as String? ?? 'notfound',
      studentId: json['studentId'] as String?,
      portalName: json['portalName'] as String?,
    );
  }

  final String state;
  final String? studentId;
  final String? portalName;

  bool get isValid => state == 'valid';

  /// Why the link can't be used, in the web's words.
  String get problem {
    final portal = (portalName == null || portalName!.isEmpty)
        ? 'the portal you came from'
        : portalName!;
    return switch (state) {
      'expired' => 'This registration link has expired. Go back to $portal and start again.',
      'replaced' =>
        'This registration link has been replaced by a newer one. Go back to $portal and start again.',
      'used' => 'This registration link has already been used. Sign in to your account instead.',
      _ => 'This registration link is not valid.',
    };
  }
}

import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/api_exception.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/mentorship/domain/mentorship_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'mentorship_repository.g.dart';

class MentorshipRepository {
  const MentorshipRepository(this._api);

  final MemberApi _api;

  Future<Paged<MentorProfile>> mentors({String search = '', int page = 1, int pageSize = 20}) =>
      _api.get(
        'mentorship/mentors',
        (d) => Paged.fromJson(d, MentorProfile.fromJson),
        query: {'page': page, 'pageSize': pageSize, 'search': search.trim()},
      );

  /// The member's own mentor profile, or null if they never applied.
  Future<MentorProfile?> myProfile() async {
    try {
      return await _api.get(
        'mentorship/mentor-profile/mine',
        (d) => MentorProfile.fromJson(asMap(d)),
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  /// Applies to mentor, or resubmits after a declined application. An admin reviews it.
  Future<void> applyToMentor({
    required String area,
    required String bio,
    required int maxMentees,
    String linkedInUrl = '',
    String phone = '',
  }) => _api.post(
    'mentorship/mentor-profile',
    (_) {},
    body: {
      'area': area.trim(),
      'bio': bio.trim().isEmpty ? null : bio.trim(),
      'maxMentees': maxMentees,
      'contactLinkedInUrl': linkedInUrl.trim().isEmpty ? null : linkedInUrl.trim(),
      'contactPhoneNumber': phone.trim().isEmpty ? null : phone.trim(),
    },
  );

  Future<void> request({
    required String mentorProfileId,
    required String area,
    String message = '',
  }) => _api.post(
    'mentorship/requests',
    (_) {},
    body: {
      'mentorProfileId': mentorProfileId,
      'area': area.trim(),
      'message': message.trim().isEmpty ? null : message.trim(),
    },
  );

  /// Requests the member sent. The page size is large: a member sends few.
  Future<Paged<MentorshipRequest>> myRequests({int page = 1, int pageSize = 50}) => _api.get(
    'mentorship/requests/mine',
    (d) => Paged.fromJson(d, MentorshipRequest.fromJson),
    query: {'page': page, 'pageSize': pageSize},
  );

  /// Requests to the member as a mentor.
  Future<Paged<MentorshipRequest>> incoming({int page = 1, int pageSize = 50}) => _api.get(
    'mentorship/requests/incoming',
    (d) => Paged.fromJson(d, MentorshipRequest.fromJson),
    query: {'page': page, 'pageSize': pageSize},
  );

  Future<void> decide(String requestId, {required bool accept}) =>
      _api.put('mentorship/requests/$requestId/${accept ? 'accept' : 'reject'}', (_) {});
}

@Riverpod(keepAlive: true)
MentorshipRepository mentorshipRepository(Ref ref) =>
    MentorshipRepository(ref.watch(memberApiProvider));

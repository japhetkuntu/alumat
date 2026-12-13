import 'package:freezed_annotation/freezed_annotation.dart';

part 'mentorship_models.freezed.dart';
part 'mentorship_models.g.dart';

/// A member who offers mentoring. The list only shows approved mentors with a place free.
@freezed
abstract class MentorProfile with _$MentorProfile {
  const factory MentorProfile({
    required String id,
    required String memberId,
    String? memberName,
    String? memberProfilePictureUrl,
    @Default('') String area,
    String? bio,
    @Default(3) int maxMentees,
    @Default(0) int currentMenteeCount,

    /// "Pending", "Approved" or "Rejected".
    @Default('Pending') String status,
    DateTime? createdAt,

    /// Only on the member's own profile.
    String? contactLinkedInUrl,
    String? contactPhoneNumber,
  }) = _MentorProfile;

  const MentorProfile._();

  factory MentorProfile.fromJson(Map<String, dynamic> json) => _$MentorProfileFromJson(json);

  String get name => (memberName ?? '').trim().isEmpty ? 'A member' : memberName!.trim();
  String get firstName => name.split(' ').first;
  int get placesLeft => (maxMentees - currentMenteeCount).clamp(0, maxMentees);
  bool get isFull => placesLeft == 0;
  bool get isPending => status == 'Pending';
  bool get isApproved => status == 'Approved';
  bool get isRejected => status == 'Rejected';

  /// `2 of 3 places left`.
  String get placesLabel => isFull
      ? 'No places left'
      : '$placesLeft of $maxMentees ${maxMentees == 1 ? 'place' : 'places'} left';
}

/// A request for mentoring, seen by the mentee (with the mentor's contact once accepted) or by
/// the mentor (with the mentee's name and photo).
@freezed
abstract class MentorshipRequest with _$MentorshipRequest {
  const factory MentorshipRequest({
    required String id,
    required String mentorProfileId,
    required DateTime createdAt,
    String? mentorProfileName,
    String? mentorProfilePictureUrl,
    @Default('') String menteeId,
    String? menteeName,
    String? menteeProfilePictureUrl,
    @Default('') String area,
    String? message,

    /// "Pending", "Accepted", "Rejected" or "Completed".
    @Default('Pending') String status,
    String? contactLinkedInUrl,
    String? contactPhoneNumber,
  }) = _MentorshipRequest;

  const MentorshipRequest._();

  factory MentorshipRequest.fromJson(Map<String, dynamic> json) =>
      _$MentorshipRequestFromJson(json);

  bool get isPending => status == 'Pending';
  bool get isAccepted => status == 'Accepted';
  bool get hasContact =>
      (contactLinkedInUrl ?? '').isNotEmpty || (contactPhoneNumber ?? '').isNotEmpty;

  String get mentorName =>
      (mentorProfileName ?? '').trim().isEmpty ? 'Your mentor' : mentorProfileName!.trim();
  String get menteeDisplayName =>
      (menteeName ?? '').trim().isEmpty ? 'A member' : menteeName!.trim();

  /// How the status reads to people: the API's "Rejected" is shown as "Declined".
  String get statusLabel => switch (status) {
    'Pending' => 'Waiting',
    'Accepted' => 'Accepted',
    'Rejected' => 'Declined',
    'Completed' => 'Completed',
    _ => status,
  };
}

const mentorAreaMin = 2;
const mentorAreaMax = 100;
const mentorTextMax = 1000;
const mentorMaxMenteesLimit = 10;

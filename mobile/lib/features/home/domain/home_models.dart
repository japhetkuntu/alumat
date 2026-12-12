import 'package:freezed_annotation/freezed_annotation.dart';

part 'home_models.freezed.dart';
part 'home_models.g.dart';

/// The signed-in member's own profile (`auth/me`).
@freezed
abstract class MemberProfile with _$MemberProfile {
  const factory MemberProfile({
    required String id,
    @Default('') String firstName,
    @Default('') String lastName,
    @Default('') String email,
    int? graduationYear,
    String? program,
    String? memberNumber,
    String? profilePictureUrl,
    String? jobTitle,
    String? company,
    @Default('Active') String status,
    String? employmentStatus,
  }) = _MemberProfile;

  const MemberProfile._();

  factory MemberProfile.fromJson(Map<String, dynamic> json) => _$MemberProfileFromJson(json);

  String get fullName => '$firstName $lastName'.trim();
  bool get isPensioner => employmentStatus == 'Pensioner';
}

@freezed
abstract class MembershipStatus with _$MembershipStatus {
  const factory MembershipStatus({
    @Default(false) bool isMembershipActive,
    @Default(false) bool isCurrentYearPaid,
    @Default(false) bool hasArrears,
    @Default(<int>[]) List<int> arrearsYears,
    @Default('DuesRequired') String activePolicy,
  }) = _MembershipStatus;

  factory MembershipStatus.fromJson(Map<String, dynamic> json) => _$MembershipStatusFromJson(json);
}

@freezed
abstract class ContributionSummary with _$ContributionSummary {
  const factory ContributionSummary({
    @Default(0) double totalPaid,
    @Default(0) double totalPaidThisYear,
  }) = _ContributionSummary;

  factory ContributionSummary.fromJson(Map<String, dynamic> json) =>
      _$ContributionSummaryFromJson(json);
}

/// A fundraiser or a year's dues.
@freezed
abstract class Campaign with _$Campaign {
  const factory Campaign({
    required String id,
    required String title,
    required DateTime deadline,
    @Default(0) double amountPerMember,
    double? pensionerAmountPerMember,
    @Default(0) double targetAmount,
    @Default(0) double collectedAmount,
    @Default('Active') String status,
    @Default(false) bool isMembershipCampaign,
    int? membershipYear,
  }) = _Campaign;

  const Campaign._();

  factory Campaign.fromJson(Map<String, dynamic> json) => _$CampaignFromJson(json);

  /// What this member is asked to pay: pensioners may have their own rate.
  double amountFor({required bool pensioner}) =>
      pensioner && pensionerAmountPerMember != null ? pensionerAmountPerMember! : amountPerMember;
}

enum FeedKind {
  @JsonValue('MemberJoined')
  memberJoined,
  @JsonValue('Spotlight')
  spotlight,
  @JsonValue('Birthday')
  birthday,
  @JsonValue('ForumThread')
  forumThread,
  @JsonValue('MentorJoined')
  mentorJoined,
  @JsonValue('BusinessListed')
  businessListed,
  unknown,
}

/// Something that happened among the member's people.
@freezed
abstract class FeedItem with _$FeedItem {
  const factory FeedItem({
    @JsonKey(unknownEnumValue: FeedKind.unknown) required FeedKind kind,
    required DateTime occurredAt,
    String? personId,
    @Default('') String personName,
    String? personPhotoUrl,
    int? personGraduationYear,
    @Default(false) bool sameYearGroup,
    String? title,
  }) = _FeedItem;

  factory FeedItem.fromJson(Map<String, dynamic> json) => _$FeedItemFromJson(json);
}

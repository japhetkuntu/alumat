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
    String? phone,
    String? location,
    String? linkedInUrl,
    String? bio,
    @Default(false) bool isMembershipActive,
    DateTime? membershipExpiry,
    @Default(false) bool showEmailOnDirectory,
    @Default(false) bool showPhoneOnDirectory,
    @Default(false) bool showCompanyOnDirectory,
    @Default(false) bool showBioOnDirectory,
    @Default(true) bool allowIntroductions,
    @Default(<String>[]) List<String> skills,
    @Default(<String>[]) List<String> interests,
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
    @Default(false) bool isLifetime,
  }) = _MembershipStatus;

  factory MembershipStatus.fromJson(Map<String, dynamic> json) => _$MembershipStatusFromJson(json);
}

@freezed
abstract class ContributionSummary with _$ContributionSummary {
  const factory ContributionSummary({
    @Default(0) double totalPaid,
    @Default(0) double totalPaidThisYear,
    @Default(<String>[]) List<String> paidCampaignIds,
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

    /// Dues only: the price of one month and of a lifetime. Null when that way of paying isn't offered.
    double? monthlyAmount,
    double? pensionerMonthlyAmount,
    double? lifetimeAmount,
    double? pensionerLifetimeAmount,
    @Default(0) double targetAmount,
    @Default(0) double collectedAmount,
    @Default('Active') String status,
    @Default(false) bool isMembershipCampaign,
    int? membershipYear,
    String? description,
    String? bannerImageUrl,
    String? youtubeVideoUrl,
    String? communityName,
    @Default(0) int paidCount,
    int? totalEligibleMembers,
    @Default(false) bool pledgeOnly,
    @Default(false) bool allowPledges,

    /// Who may pay right now, from the fundraiser's settings and deadline: Anyone, PledgersOnly or Nobody.
    @Default('Anyone') String givingAccess,

    /// Whether new pledges are being taken right now.
    @Default(false) bool takesPledges,
  }) = _Campaign;

  const Campaign._();

  factory Campaign.fromJson(Map<String, dynamic> json) => _$CampaignFromJson(json);

  /// What this member is asked to pay: pensioners may have their own rate.
  double amountFor({required bool pensioner}) =>
      pensioner && pensionerAmountPerMember != null ? pensionerAmountPerMember! : amountPerMember;

  /// Dues that can be paid some other way than the whole year at once.
  bool get hasDuesChoice =>
      isMembershipCampaign && (monthlyAmount != null || lifetimeAmount != null);

  double? monthlyFor({required bool pensioner}) =>
      pensioner ? pensionerMonthlyAmount ?? monthlyAmount : monthlyAmount;

  double? lifetimeFor({required bool pensioner}) =>
      pensioner ? pensionerLifetimeAmount ?? lifetimeAmount : lifetimeAmount;

  bool get isOpen => status == 'Active';

  /// Whether anyone may give (or, for dues, pay) without having pledged first.
  bool get openToAll => isMembershipCampaign || givingAccess == 'Anyone';

  /// Only members paying off a pledge can pay.
  bool get pledgersOnly => !isMembershipCampaign && givingAccess == 'PledgersOnly';

  /// The deadline has passed and the fundraiser is set to take nothing after it.
  bool get ended => !isMembershipCampaign && givingAccess == 'Nobody';

  /// A fundraiser with no target keeps collecting: show what is raised, with no bar.
  bool get openEnded => !isMembershipCampaign && targetAmount <= 0;

  /// How far along it is, 0 to 1: members paid for dues, money raised for a fundraiser.
  double get progress {
    if (isMembershipCampaign) {
      final eligible = totalEligibleMembers ?? 0;
      return eligible <= 0 ? 0 : (paidCount / eligible).clamp(0, 1);
    }
    return targetAmount <= 0 ? 0 : (collectedAmount / targetAmount).clamp(0, 1);
  }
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

    /// The thing the item is about, such as the spotlight to open.
    String? entityId,
    @Default('') String personName,
    String? personPhotoUrl,
    int? personGraduationYear,
    @Default(false) bool sameYearGroup,
    String? title,
  }) = _FeedItem;

  factory FeedItem.fromJson(Map<String, dynamic> json) => _$FeedItemFromJson(json);
}

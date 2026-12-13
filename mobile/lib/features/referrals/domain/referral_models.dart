import 'package:freezed_annotation/freezed_annotation.dart';

part 'referral_models.freezed.dart';
part 'referral_models.g.dart';

/// Points the server gives: for someone who joins with the member's link, and more once they pay dues.
abstract final class ReferralPoints {
  static const joined = 10;
  static const paidDuesBonus = 15;
}

/// The member's own code and how their invitations have gone.
@freezed
abstract class ReferralInfo with _$ReferralInfo {
  const factory ReferralInfo({
    @Default('') String referralCode,
    @Default(0) int totalReferrals,
    @Default(0) int pendingReferrals,
    @Default(0) int registeredReferrals,
    @Default(0) int membershipPaidReferrals,
    @Default(0) int points,

    /// Null until the member has any points.
    int? rank,
    @Default(false) bool hasReferrerBadge,
  }) = _ReferralInfo;

  factory ReferralInfo.fromJson(Map<String, dynamic> json) => _$ReferralInfoFromJson(json);
}

/// Someone the member invited, and how far they have come.
@freezed
abstract class Referral with _$Referral {
  const factory Referral({
    required String id,
    required DateTime createdAt,
    @Default('') String referredEmail,
    String? referredMemberId,
    String? referredMemberName,

    /// Pending (invited), Registered (joined) or MembershipPaid (paid dues).
    @Default('Pending') String status,
  }) = _Referral;

  const Referral._();

  factory Referral.fromJson(Map<String, dynamic> json) => _$ReferralFromJson(json);

  bool get joined => status == 'Registered' || status == 'MembershipPaid';
  bool get paidDues => status == 'MembershipPaid';

  /// Their name once they have joined, else the address the invitation went to.
  String get who {
    final name = referredMemberName?.trim();
    return joined && name != null && name.isNotEmpty ? name : referredEmail;
  }
}

/// One of the community's top referrers.
@freezed
abstract class ReferrerStanding with _$ReferrerStanding {
  const factory ReferrerStanding({
    required int rank,
    required String memberId,
    @Default('') String name,
    String? profilePictureUrl,
    @Default(0) int points,

    /// People who joined with their link.
    @Default(0) int totalReferrals,
    @Default(0) int membershipPaidReferrals,
  }) = _ReferrerStanding;

  factory ReferrerStanding.fromJson(Map<String, dynamic> json) => _$ReferrerStandingFromJson(json);
}

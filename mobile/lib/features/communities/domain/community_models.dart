import 'package:freezed_annotation/freezed_annotation.dart';

part 'community_models.freezed.dart';
part 'community_models.g.dart';

/// A group inside the community: a chapter, a committee or a team, with its own events and discussion.
@freezed
abstract class Community with _$Community {
  const factory Community({
    required String id,
    required String name,
    String? description,
    String? coverImageUrl,
    @Default(0) int memberCount,

    /// "Approved", "Pending" or "Rejected"; null when the member has never asked.
    String? myStatus,

    /// "Leader" or "Member", only once approved.
    String? myRole,

    /// What the administrators call this group (Chapter, Committee…); null reads as a plain group.
    String? kind,
  }) = _Community;

  const Community._();

  factory Community.fromJson(Map<String, dynamic> json) => _$CommunityFromJson(json);

  bool get isMember => myStatus == 'Approved';
  bool get isPending => myStatus == 'Pending';
  bool get isLeader => isMember && myRole == 'Leader';

  /// "1 member", "24 members".
  String get membersLabel => '$memberCount ${memberCount == 1 ? 'member' : 'members'}';

  /// The description as plain text, for lists.
  String get excerpt => (description ?? '')
      .replaceAll(RegExp(r'<(br|/p|/li|/h\d)[^>]*>', caseSensitive: false), ' ')
      .replaceAll(RegExp('<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&#39;', "'")
      .replaceAll('&quot;', '"')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

@freezed
abstract class CommunityMember with _$CommunityMember {
  const factory CommunityMember({
    required String memberId,
    @Default('') String name,
    String? profilePictureUrl,
    @Default('Member') String role,
  }) = _CommunityMember;

  const CommunityMember._();

  factory CommunityMember.fromJson(Map<String, dynamic> json) => _$CommunityMemberFromJson(json);

  bool get isLeader => role == 'Leader';
}

@freezed
abstract class JoinRequest with _$JoinRequest {
  const factory JoinRequest({
    required String membershipId,
    required String memberId,
    required DateTime requestedAt,
    @Default('') String memberName,
    String? profilePictureUrl,
  }) = _JoinRequest;

  factory JoinRequest.fromJson(Map<String, dynamic> json) => _$JoinRequestFromJson(json);
}

import 'package:freezed_annotation/freezed_annotation.dart';

part 'blocked_member.freezed.dart';
part 'blocked_member.g.dart';

/// Someone the member blocked. Neither sees the other's forum posts or introductions.
@freezed
abstract class BlockedMember with _$BlockedMember {
  const factory BlockedMember({
    required String id,
    @Default('') String name,
    String? photoUrl,
    int? graduationYear,
  }) = _BlockedMember;

  factory BlockedMember.fromJson(Map<String, dynamic> json) => _$BlockedMemberFromJson(json);
}

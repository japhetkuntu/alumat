import 'package:freezed_annotation/freezed_annotation.dart';

part 'directory_models.freezed.dart';
part 'directory_models.g.dart';

/// A member as the directory shows them. Contact details are present only when that member chose
/// to show them; the server decides, never the app.
@freezed
abstract class DirectoryMember with _$DirectoryMember {
  const factory DirectoryMember({
    required String id,
    @Default('') String firstName,
    @Default('') String lastName,
    @Default(0) int graduationYear,
    String? email,
    String? phone,
    String? departmentName,
    String? company,
    String? jobTitle,
    String? location,
    String? linkedInUrl,
    String? bio,
    String? profilePictureUrl,
    @Default(<String>[]) List<String> skills,
    @Default(<String>[]) List<String> interests,
  }) = _DirectoryMember;

  const DirectoryMember._();

  factory DirectoryMember.fromJson(Map<String, dynamic> json) => _$DirectoryMemberFromJson(json);

  String get fullName => '$firstName $lastName'.trim();

  /// "Civil Engineer at GCB Bank", or whichever half is known.
  String? get role {
    final job = jobTitle?.trim() ?? '';
    final at = company?.trim() ?? '';
    if (job.isEmpty && at.isEmpty) return null;
    if (job.isEmpty) return at;
    if (at.isEmpty) return job;
    return '$job at $at';
  }

  bool get hasContact =>
      (email?.isNotEmpty ?? false) ||
      (phone?.isNotEmpty ?? false) ||
      (linkedInUrl?.isNotEmpty ?? false);
}

@freezed
abstract class DirectorySuggestion with _$DirectorySuggestion {
  const factory DirectorySuggestion({
    required DirectoryMember member,
    @Default(<String>[]) List<String> reasons,
  }) = _DirectorySuggestion;

  factory DirectorySuggestion.fromJson(Map<String, dynamic> json) =>
      _$DirectorySuggestionFromJson(json);
}

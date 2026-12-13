import 'package:freezed_annotation/freezed_annotation.dart';

part 'spotlight_models.freezed.dart';
part 'spotlight_models.g.dart';

/// Someone else celebrated in the same birthday spotlight.
@freezed
abstract class Celebrant with _$Celebrant {
  const factory Celebrant({
    required String memberId,
    required String name,
    String? profilePictureUrl,
  }) = _Celebrant;

  factory Celebrant.fromJson(Map<String, dynamic> json) => _$CelebrantFromJson(json);
}

/// A member's story, shared by them or by the institution, or a birthday the app wishes on everyone's behalf.
@freezed
abstract class Spotlight with _$Spotlight {
  const factory Spotlight({
    required String id,
    required String title,
    required DateTime createdAt,
    @Default('') String memberId,
    String? memberName,
    String? memberProfilePictureUrl,
    int? memberGraduationYear,
    @Default('') String story,
    String? imageUrl,
    @Default('Approved') String status,
    DateTime? featuredMonth,
    @Default(false) bool isFeatured,
    @Default('Manual') String type,
    @Default(<Celebrant>[]) List<Celebrant> coCelebrants,
  }) = _Spotlight;

  const Spotlight._();

  factory Spotlight.fromJson(Map<String, dynamic> json) => _$SpotlightFromJson(json);

  bool get isBirthday => type == 'Birthday';
  bool get isPublished => status == 'Approved';
  bool get isUnderReview => status == 'Pending';
  bool get isDeclined => status == 'Rejected';

  /// Everyone the story is about: the member, then anyone sharing their birthday.
  List<Celebrant> get people => [
    Celebrant(
      memberId: memberId,
      name: memberName ?? 'A member',
      profilePictureUrl: memberProfilePictureUrl,
    ),
    ...coCelebrants,
  ];

  /// "Kwabena Appiah", "Kwabena Appiah & Dzifa Addo" or "Kwabena Appiah + 3 others".
  String get peopleLabel {
    final first = memberName ?? 'A member';
    return switch (coCelebrants.length) {
      0 => first,
      1 => '$first & ${coCelebrants.first.name}',
      final n => '$first + $n others',
    };
  }

  /// The story's paragraphs, as the member wrote them with blank lines between.
  List<String> get paragraphs => story
      .replaceAll('\r\n', '\n')
      .split(RegExp(r'\n\s*\n'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();
}

import 'package:freezed_annotation/freezed_annotation.dart';

part 'poll_models.freezed.dart';
part 'poll_models.g.dart';

/// "Scheduled", "Open" or "Closed", worked out by the API from the dates.
abstract final class PollState {
  static const scheduled = 'Scheduled';
  static const open = 'Open';
  static const closed = 'Closed';
}

@freezed
abstract class PollSummary with _$PollSummary {
  const factory PollSummary({
    required String id,
    required String title,
    required DateTime opensAt,
    required DateTime closesAt,
    String? description,
    @Default(PollState.open) String state,
    @Default('Everyone') String audience,
    @Default(0) int positionCount,
    @Default(false) bool hasVoted,
    @Default(false) bool resultsVisible,
  }) = _PollSummary;

  const PollSummary._();

  factory PollSummary.fromJson(Map<String, dynamic> json) => _$PollSummaryFromJson(json);

  bool get isOpen => state == PollState.open;
  bool get needsVote => isOpen && !hasVoted;
}

@freezed
abstract class PollAspirant with _$PollAspirant {
  const factory PollAspirant({
    required String id,
    required String name,
    String? details,
    String? photoUrl,
    String? memberId,
  }) = _PollAspirant;

  const PollAspirant._();

  factory PollAspirant.fromJson(Map<String, dynamic> json) => _$PollAspirantFromJson(json);

  String get firstName => name.trim().split(' ').first;
}

/// A position on the ballot. With one aspirant it is a Yes / No question about them.
@freezed
abstract class PollPosition with _$PollPosition {
  const factory PollPosition({
    required String id,
    required String title,
    String? description,
    @Default(false) bool isYesNo,
    @Default(<PollAspirant>[]) List<PollAspirant> aspirants,
  }) = _PollPosition;

  factory PollPosition.fromJson(Map<String, dynamic> json) => _$PollPositionFromJson(json);
}

@freezed
abstract class PollDetail with _$PollDetail {
  const factory PollDetail({
    required String id,
    required String title,
    required DateTime opensAt,
    required DateTime closesAt,
    String? description,
    @Default(PollState.open) String state,
    @Default('Everyone') String audience,
    @Default(false) bool hasVoted,
    DateTime? votedAt,
    @Default(false) bool canVote,
    @Default(false) bool resultsVisible,
    @Default(<PollPosition>[]) List<PollPosition> positions,
  }) = _PollDetail;

  factory PollDetail.fromJson(Map<String, dynamic> json) => _$PollDetailFromJson(json);
}

@freezed
abstract class PollOptionResult with _$PollOptionResult {
  const factory PollOptionResult({
    required String aspirantId,
    required String name,
    String? photoUrl,
    @Default(0) int votes,
    @Default(0) double percent,
    @Default(false) bool leads,
  }) = _PollOptionResult;

  factory PollOptionResult.fromJson(Map<String, dynamic> json) => _$PollOptionResultFromJson(json);
}

@freezed
abstract class PollPositionResult with _$PollPositionResult {
  const factory PollPositionResult({
    required String positionId,
    required String title,
    @Default(false) bool isYesNo,
    @Default(0) int totalVotes,
    @Default(0) int abstained,
    @Default(<PollOptionResult>[]) List<PollOptionResult> options,
    @Default(0) int yes,
    @Default(0) int no,
    bool? passed,
    @Default(false) bool tied,
  }) = _PollPositionResult;

  factory PollPositionResult.fromJson(Map<String, dynamic> json) =>
      _$PollPositionResultFromJson(json);
}

@freezed
abstract class PollResults with _$PollResults {
  const factory PollResults({
    required String pollId,
    required String title,
    @Default(PollState.open) String state,
    @Default(0) int voted,
    @Default(0) int eligible,
    @Default(<PollPositionResult>[]) List<PollPositionResult> positions,
  }) = _PollResults;

  const PollResults._();

  factory PollResults.fromJson(Map<String, dynamic> json) => _$PollResultsFromJson(json);

  int get turnout => eligible == 0 ? 0 : (voted * 100 / eligible).round();
}

/// One answer on the ballot: a candidate, Yes or No about the only aspirant, or Abstain.
enum BallotChoice {
  candidate('Candidate'),
  yes('Yes'),
  no('No'),
  abstain('Abstain');

  BallotChoice(this.api);

  final String api;
}

@immutable
class BallotAnswer {
  const BallotAnswer(this.choice, [this.aspirantId]);

  final BallotChoice choice;
  final String? aspirantId;

  @override
  bool operator ==(Object other) =>
      other is BallotAnswer && other.choice == choice && other.aspirantId == aspirantId;

  @override
  int get hashCode => Object.hash(choice, aspirantId);
}

/// How an answer reads on the review step.
String describeAnswer(PollPosition position, BallotAnswer? answer) {
  if (answer == null) return 'Not answered';
  if (answer.choice == BallotChoice.abstain) return 'Abstain';
  final name = position.aspirants.where((a) => a.id == answer.aspirantId).firstOrNull?.name ?? '';
  return switch (answer.choice) {
    BallotChoice.yes => 'Yes for $name',
    BallotChoice.no => 'No for $name',
    _ => name,
  };
}

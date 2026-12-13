import 'package:freezed_annotation/freezed_annotation.dart';

part 'leaderboard_models.freezed.dart';
part 'leaderboard_models.g.dart';

/// Where one year group stands: how many of its members paid this year's dues, what they gave and how often
/// they turned up to events.
@freezed
abstract class YearGroupStanding with _$YearGroupStanding {
  const factory YearGroupStanding({
    required int yearGroup,
    @Default(0) int totalMembers,
    @Default(0) int membershipPaidCount,

    /// Percent, to one decimal place.
    @Default(0) double membershipRate,

    /// Null when so few of the year have given that the total would be one person's own giving.
    double? totalContributed,
    @Default(0) int eventAttendanceCount,
  }) = _YearGroupStanding;

  const YearGroupStanding._();

  factory YearGroupStanding.fromJson(Map<String, dynamic> json) =>
      _$YearGroupStandingFromJson(json);

  /// "86%": the rate the board ranks on, rounded as the web shows it.
  String get rateLabel => '${membershipRate.round()}%';
}

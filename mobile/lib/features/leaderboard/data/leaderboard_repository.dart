import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/leaderboard/domain/leaderboard_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'leaderboard_repository.g.dart';

class LeaderboardRepository {
  const LeaderboardRepository(this._api);

  final MemberApi _api;

  /// Every year group, best first: by share of members who paid this year's dues, then by giving.
  Future<List<YearGroupStanding>> standings() => _api.get(
    'leaderboard',
    (d) => [
      for (final e in d as List<dynamic>? ?? const [])
        YearGroupStanding.fromJson(e as Map<String, dynamic>),
    ],
  );
}

@Riverpod(keepAlive: true)
LeaderboardRepository leaderboardRepository(Ref ref) =>
    LeaderboardRepository(ref.watch(memberApiProvider));

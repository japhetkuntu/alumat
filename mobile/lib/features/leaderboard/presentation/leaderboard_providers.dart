import 'package:alumunion_app/features/leaderboard/data/leaderboard_repository.dart';
import 'package:alumunion_app/features/leaderboard/domain/leaderboard_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'leaderboard_providers.g.dart';

@riverpod
Future<List<YearGroupStanding>> leaderboard(Ref ref) =>
    ref.watch(leaderboardRepositoryProvider).standings();

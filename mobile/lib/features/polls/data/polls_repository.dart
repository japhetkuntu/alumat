import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/polls/domain/poll_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'polls_repository.g.dart';

class PollsRepository {
  const PollsRepository(this._api);

  final MemberApi _api;

  Future<List<PollSummary>> list() => _api.get('polls', (d) => listOf(d, PollSummary.fromJson));

  Future<PollDetail> byId(String id) => _api.get('polls/$id', (d) => PollDetail.fromJson(asMap(d)));

  Future<PollResults> results(String id) =>
      _api.get('polls/$id/results', (d) => PollResults.fromJson(asMap(d)));

  /// Sends the whole ballot at once: one answer for every position.
  Future<void> vote(String id, Map<String, BallotAnswer> answers) => _api.post(
    'polls/$id/vote',
    (_) {},
    body: {
      'choices': [
        for (final e in answers.entries)
          {'positionId': e.key, 'aspirantId': e.value.aspirantId, 'choice': e.value.choice.api},
      ],
    },
  );
}

@Riverpod(keepAlive: true)
PollsRepository pollsRepository(Ref ref) => PollsRepository(ref.watch(memberApiProvider));

import 'package:alumunion_app/features/polls/data/polls_repository.dart';
import 'package:alumunion_app/features/polls/domain/poll_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'polls_providers.g.dart';

@riverpod
Future<List<PollSummary>> polls(Ref ref) => ref.watch(pollsRepositoryProvider).list();

@riverpod
Future<PollDetail> poll(Ref ref, String id) => ref.watch(pollsRepositoryProvider).byId(id);

@riverpod
Future<PollResults> pollResults(Ref ref, String id) =>
    ref.watch(pollsRepositoryProvider).results(id);

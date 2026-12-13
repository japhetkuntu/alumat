import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/features/jobs/data/jobs_repository.dart';
import 'package:alumunion_app/features/jobs/domain/job_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'jobs_providers.g.dart';

@riverpod
class JobList extends _$JobList {
  @override
  Future<PagedList<Job>> build(JobQuery query) async =>
      PagedList.first(await ref.watch(jobsRepositoryProvider).list(query));

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(jobsRepositoryProvider).list(query, page: page),
  );
}

@riverpod
Future<Job> job(Ref ref, String id) => ref.watch(jobsRepositoryProvider).byId(id);

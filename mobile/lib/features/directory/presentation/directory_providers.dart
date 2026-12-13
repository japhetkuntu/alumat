import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/features/directory/data/directory_repository.dart';
import 'package:alumunion_app/features/directory/domain/directory_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'directory_providers.g.dart';

/// Members matching [query] (everyone, when it is empty), a page at a time.
@riverpod
class DirectorySearch extends _$DirectorySearch {
  @override
  Future<PagedList<DirectoryMember>> build(String query) async =>
      PagedList.first(await ref.watch(directoryRepositoryProvider).search(query: query));

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(directoryRepositoryProvider).search(query: query, page: page),
  );
}

@riverpod
Future<List<DirectorySuggestion>> directorySuggestions(Ref ref) =>
    ref.watch(directoryRepositoryProvider).suggestions();

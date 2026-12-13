import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/features/resources/data/resources_repository.dart';
import 'package:alumunion_app/features/resources/domain/resource_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'resources_providers.g.dart';

@riverpod
class ResourceList extends _$ResourceList {
  @override
  Future<PagedList<Resource>> build(ResourceQuery query) async =>
      PagedList.first(await ref.watch(resourcesRepositoryProvider).list(query));

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(resourcesRepositoryProvider).list(query, page: page),
  );
}

@riverpod
Future<Resource> resource(Ref ref, String id) => ref.watch(resourcesRepositoryProvider).byId(id);

import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/features/spotlights/data/spotlights_repository.dart';
import 'package:alumunion_app/features/spotlights/domain/spotlight_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'spotlights_providers.g.dart';

@riverpod
class SpotlightList extends _$SpotlightList {
  @override
  Future<PagedList<Spotlight>> build() async =>
      PagedList.first(await ref.watch(spotlightsRepositoryProvider).list());

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(spotlightsRepositoryProvider).list(page: page),
  );
}

@riverpod
Future<List<Spotlight>> mySpotlights(Ref ref) => ref.watch(spotlightsRepositoryProvider).mine();

@riverpod
Future<Spotlight> spotlight(Ref ref, String id) => ref.watch(spotlightsRepositoryProvider).byId(id);

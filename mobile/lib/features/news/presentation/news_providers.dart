import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/features/news/data/news_repository.dart';
import 'package:alumunion_app/features/news/domain/news_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'news_providers.g.dart';

@riverpod
class NewsList extends _$NewsList {
  @override
  Future<PagedList<NewsPost>> build() async =>
      PagedList.first(await ref.watch(newsRepositoryProvider).list());

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(newsRepositoryProvider).list(page: page),
  );
}

@riverpod
Future<NewsPost> newsPost(Ref ref, String id) => ref.watch(newsRepositoryProvider).byId(id);

@riverpod
Future<List<NewsPost>> groupNews(Ref ref, String communityId) async =>
    (await ref.watch(newsRepositoryProvider).forGroup(communityId)).items;

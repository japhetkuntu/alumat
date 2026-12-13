import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/features/albums/data/albums_repository.dart';
import 'package:alumunion_app/features/albums/domain/album_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'albums_providers.g.dart';

@riverpod
class AlbumList extends _$AlbumList {
  @override
  Future<PagedList<PhotoAlbum>> build(String search) async =>
      PagedList.first(await ref.watch(albumsRepositoryProvider).list(search: search));

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(albumsRepositoryProvider).list(search: search, page: page),
  );
}

@riverpod
Future<PhotoAlbum> album(Ref ref, String id) => ref.watch(albumsRepositoryProvider).byId(id);

@riverpod
class AlbumPhotos extends _$AlbumPhotos {
  @override
  Future<PagedList<AlbumPhoto>> build(String albumId) async =>
      PagedList.first(await ref.watch(albumsRepositoryProvider).photos(albumId));

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(albumsRepositoryProvider).photos(albumId, page: page),
  );
}

import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/albums/domain/album_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'albums_repository.g.dart';

class AlbumsRepository {
  const AlbumsRepository(this._api);

  final MemberApi _api;

  /// The albums the member can see, newest first.
  Future<Paged<PhotoAlbum>> list({String search = '', int page = 1, int pageSize = 20}) => _api.get(
    'albums',
    (d) => Paged.fromJson(d, PhotoAlbum.fromJson),
    query: {'page': page, 'pageSize': pageSize, 'search': search.trim()},
  );

  Future<PhotoAlbum> byId(String id) =>
      _api.get('albums/$id', (d) => PhotoAlbum.fromJson(asMap(d)));

  /// An album's photos a page at a time, newest first, as the web shows them.
  Future<Paged<AlbumPhoto>> photos(String albumId, {int page = 1, int pageSize = 30}) => _api.get(
    'albums/$albumId/photos',
    (d) => Paged.fromJson(d, AlbumPhoto.fromJson),
    query: {'page': page, 'pageSize': pageSize},
  );
}

@Riverpod(keepAlive: true)
AlbumsRepository albumsRepository(Ref ref) => AlbumsRepository(ref.watch(memberApiProvider));

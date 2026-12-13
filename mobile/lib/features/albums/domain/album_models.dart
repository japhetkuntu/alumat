import 'package:freezed_annotation/freezed_annotation.dart';

part 'album_models.freezed.dart';
part 'album_models.g.dart';

/// A photo album: the institution's, a group's (its approved members only) or a year group's.
@freezed
abstract class PhotoAlbum with _$PhotoAlbum {
  const factory PhotoAlbum({
    required String id,
    required String title,
    required DateTime createdAt,
    String? description,
    String? coverImageUrl,
    @Default(0) int photoCount,
    String? communityId,
    List<int>? yearGroups,
  }) = _PhotoAlbum;

  const PhotoAlbum._();

  factory PhotoAlbum.fromJson(Map<String, dynamic> json) => _$PhotoAlbumFromJson(json);

  bool get isForGroup => communityId != null;
  bool get isForYears => yearGroups?.isNotEmpty ?? false;

  String get countLabel => switch (photoCount) {
    0 => 'No photos yet',
    1 => '1 photo',
    final n => '$n photos',
  };
}

@freezed
abstract class AlbumPhoto with _$AlbumPhoto {
  const factory AlbumPhoto({
    required String id,
    required String url,
    required DateTime createdAt,
    String? caption,
  }) = _AlbumPhoto;

  factory AlbumPhoto.fromJson(Map<String, dynamic> json) => _$AlbumPhotoFromJson(json);
}

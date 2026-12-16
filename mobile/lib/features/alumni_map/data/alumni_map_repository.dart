import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/core/widgets/tile_map.dart';
import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'alumni_map_repository.g.dart';

/// A member who chose to appear on the map. The server sends no contact details here.
class MapMember {
  const MapMember({
    required this.id,
    required this.name,
    required this.point,
    this.location,
    this.graduationYear = 0,
    this.photoUrl,
  });

  factory MapMember.fromJson(Map<String, dynamic> json) => MapMember(
    id: json['id'] as String,
    name: '${json['firstName'] ?? ''} ${json['lastName'] ?? ''}'.trim(),
    point: GeoPoint((json['latitude'] as num).toDouble(), (json['longitude'] as num).toDouble()),
    location: json['location'] as String?,
    graduationYear: json['graduationYear'] as int? ?? 0,
    photoUrl: json['profilePictureUrl'] as String?,
  );

  final String id;
  final String name;
  final GeoPoint point;
  final String? location;
  final int graduationYear;
  final String? photoUrl;
}

class AlumniMapRepository {
  const AlumniMapRepository(this._api);

  final MemberApi _api;

  Future<List<MapMember>> members() => _api.get(
    'directory/map',
    (d) => [for (final e in d as List<dynamic>? ?? const []) MapMember.fromJson(asMap(e))],
  );

  /// Puts the member on the map at [point], rounded to about 11 km before it leaves the phone.
  Future<void> join(GeoPoint point, {required String location}) => _api.put(
    'auth/me',
    (_) {},
    body: FormData.fromMap({
      'ShowOnAlumniMap': 'true',
      'MapLatitude': point.latitude.toStringAsFixed(1),
      'MapLongitude': point.longitude.toStringAsFixed(1),
      'Location': location,
    }),
  );

  Future<void> leave() =>
      _api.put('auth/me', (_) {}, body: FormData.fromMap({'ShowOnAlumniMap': 'false'}));
}

@Riverpod(keepAlive: true)
AlumniMapRepository alumniMapRepository(Ref ref) =>
    AlumniMapRepository(ref.watch(memberApiProvider));

@riverpod
Future<List<MapMember>> mapMembers(Ref ref) => ref.watch(alumniMapRepositoryProvider).members();

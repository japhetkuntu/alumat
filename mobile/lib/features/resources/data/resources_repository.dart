import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/resources/domain/resource_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'resources_repository.g.dart';

class ResourcesRepository {
  const ResourcesRepository(this._api);

  final MemberApi _api;

  /// The institution's resources and those of the groups the member belongs to, newest first.
  Future<Paged<Resource>> list(ResourceQuery query, {int page = 1, int pageSize = 20}) => _api.get(
    'resources',
    (d) => Paged.fromJson(d, Resource.fromJson),
    query: {
      'page': page,
      'pageSize': pageSize,
      'category': query.category,
      'search': query.search.trim(),
    },
  );

  Future<Resource> byId(String id) => _api.get('resources/$id', (d) => Resource.fromJson(asMap(d)));

  /// Counts an open or download, the way the web does.
  Future<void> countOpen(String id) => _api.post('resources/$id/download', (_) {});
}

@Riverpod(keepAlive: true)
ResourcesRepository resourcesRepository(Ref ref) =>
    ResourcesRepository(ref.watch(memberApiProvider));

import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/directory/domain/directory_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'directory_repository.g.dart';

class DirectoryRepository {
  const DirectoryRepository(this._api);

  final MemberApi _api;

  Future<Paged<DirectoryMember>> search({String? query, int page = 1, int pageSize = 25}) =>
      _api.get(
        'directory',
        (d) => Paged.fromJson(d, DirectoryMember.fromJson),
        query: {'page': page, 'pageSize': pageSize, 'search': query?.trim()},
      );

  Future<List<DirectorySuggestion>> suggestions() =>
      _api.get('directory/suggestions', (d) => listOf(d, DirectorySuggestion.fromJson));
}

@Riverpod(keepAlive: true)
DirectoryRepository directoryRepository(Ref ref) =>
    DirectoryRepository(ref.watch(memberApiProvider));

import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/spotlights/domain/spotlight_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'spotlights_repository.g.dart';

class SpotlightsRepository {
  const SpotlightsRepository(this._api);

  final MemberApi _api;

  /// Published stories, the month's featured ones first, as the web lists them.
  Future<Paged<Spotlight>> list({int page = 1, int pageSize = 10}) => _api.get(
    'spotlights',
    (d) => Paged.fromJson(d, Spotlight.fromJson),
    query: {'page': page, 'pageSize': pageSize},
  );

  Future<Spotlight> byId(String id) =>
      _api.get('spotlights/$id', (d) => Spotlight.fromJson(asMap(d)));

  /// Everything the member has sent in, newest first, with where each stands.
  Future<List<Spotlight>> mine() => _api.get(
    'spotlights/mine',
    (d) => [
      for (final e in d as List<dynamic>? ?? const [])
        Spotlight.fromJson(e as Map<String, dynamic>),
    ],
  );

  Future<void> submit({required String title, required String story}) =>
      _api.post('spotlights', (_) {}, body: {'title': title.trim(), 'story': story.trim()});
}

@Riverpod(keepAlive: true)
SpotlightsRepository spotlightsRepository(Ref ref) =>
    SpotlightsRepository(ref.watch(memberApiProvider));

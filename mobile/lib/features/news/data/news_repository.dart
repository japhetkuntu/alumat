import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/news/domain/news_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'news_repository.g.dart';

class NewsRepository {
  const NewsRepository(this._api);

  final MemberApi _api;

  Future<Paged<NewsPost>> list({int page = 1, int pageSize = 20}) => _api.get(
    'news',
    (d) => Paged.fromJson(d, NewsPost.fromJson),
    query: {'page': page, 'pageSize': pageSize},
  );

  /// The latest posts for one group. Only its approved members can read them.
  Future<Paged<NewsPost>> forGroup(String communityId) => _api.get(
    'news',
    (d) => Paged.fromJson(d, NewsPost.fromJson),
    query: {'communityId': communityId, 'pageSize': 5},
  );

  Future<NewsPost> byId(String id) =>
      _api.get('news/$id', (d) => NewsPost.fromJson(d! as Map<String, dynamic>));
}

@Riverpod(keepAlive: true)
NewsRepository newsRepository(Ref ref) => NewsRepository(ref.watch(memberApiProvider));

import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/forum/domain/forum_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'forum_repository.g.dart';

class ForumRepository {
  const ForumRepository(this._api);

  final MemberApi _api;

  Future<List<ForumCategory>> categories() => _api.get(
    'forum/categories',
    (d) =>
        Paged.fromJson(d, ForumCategory.fromJson).items
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
  );

  Future<Paged<ForumThread>> threads(ThreadQuery query, {int page = 1, int pageSize = 20}) =>
      _api.get(
        'forum/threads',
        (d) => Paged.fromJson(d, ForumThread.fromJson),
        query: {
          'page': page,
          'pageSize': pageSize,
          'categoryId': query.categoryId,
          'filter': query.sort.apiValue,
          'search': query.search.trim(),
          'communityId': query.communityId,
        },
      );

  Future<ForumThread> thread(String id) =>
      _api.get('forum/threads/$id', (d) => ForumThread.fromJson(asMap(d)));

  /// The opening post first, then the replies, oldest first.
  Future<Paged<ForumPost>> posts(String threadId, {int page = 1, int pageSize = 30}) => _api.get(
    'forum/threads/$threadId/posts',
    (d) => Paged.fromJson(d, ForumPost.fromJson),
    query: {'page': page, 'pageSize': pageSize},
  );

  Future<ForumThread> createThread({
    required String title,
    required String content,
    String? categoryId,
    String? communityId,
  }) => _api.post(
    'forum/threads',
    (d) => ForumThread.fromJson(asMap(d)),
    body: {
      'title': title.trim(),
      'content': content.trim(),
      'categoryId': ?categoryId,
      'communityId': ?communityId,
    },
  );

  Future<ForumPost> reply(String threadId, String content) => _api.post(
    'forum/threads/$threadId/reply',
    (d) => ForumPost.fromJson(asMap(d)),
    body: {'content': content.trim()},
  );

  /// Marks someone else's reply helpful, or takes the mark back. Nobody is notified.
  Future<({bool marked, int helpfulCount})> toggleHelpful(String postId) =>
      _api.post('forum/posts/$postId/helpful', (d) {
        final json = asMap(d);
        return (
          marked: json['marked'] as bool? ?? false,
          helpfulCount: (json['helpfulCount'] as num?)?.toInt() ?? 0,
        );
      });
}

@Riverpod(keepAlive: true)
ForumRepository forumRepository(Ref ref) => ForumRepository(ref.watch(memberApiProvider));

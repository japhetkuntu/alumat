import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/features/forum/data/forum_repository.dart';
import 'package:alumunion_app/features/forum/domain/forum_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'forum_providers.g.dart';

@riverpod
Future<List<ForumCategory>> forumCategories(Ref ref) =>
    ref.watch(forumRepositoryProvider).categories();

@riverpod
class ThreadList extends _$ThreadList {
  @override
  Future<PagedList<ForumThread>> build(ThreadQuery query) async =>
      PagedList.first(await ref.watch(forumRepositoryProvider).threads(query));

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(forumRepositoryProvider).threads(query, page: page),
  );
}

@riverpod
Future<ForumThread> forumThread(Ref ref, String id) =>
    ref.watch(forumRepositoryProvider).thread(id);

/// A thread's posts: the opening post, then the replies.
@riverpod
class ThreadPosts extends _$ThreadPosts {
  @override
  Future<PagedList<ForumPost>> build(String threadId) async =>
      PagedList.first(await ref.watch(forumRepositoryProvider).posts(threadId));

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(forumRepositoryProvider).posts(threadId, page: page),
  );

  /// Posts a reply. It joins the list when the last page is already showing; otherwise it is
  /// there when the member reaches the end.
  Future<void> reply(String content) async {
    final post = await ref.read(forumRepositoryProvider).reply(threadId, content);
    final current = state.value;
    if (current != null && !current.hasMore) {
      state = AsyncData(current.copyWith(items: [...current.items, post]));
    }
    ref
      ..invalidate(forumThreadProvider(threadId))
      ..invalidate(threadListProvider);
  }

  /// Marks a reply helpful or takes the mark back. Shown at once, then settled by the server's
  /// count, and put back as it was if the call fails.
  Future<void> toggleHelpful(String postId) async {
    final before = state.value;
    if (before == null) return;
    ForumPost flip(ForumPost p) => p.id != postId
        ? p
        : p.copyWith(
            markedHelpfulByMe: !p.markedHelpfulByMe,
            helpfulCount: p.helpfulCount + (p.markedHelpfulByMe ? -1 : 1),
          );
    state = AsyncData(before.copyWith(items: before.items.map(flip).toList()));
    try {
      final result = await ref.read(forumRepositoryProvider).toggleHelpful(postId);
      final now = state.value;
      if (now == null) return;
      state = AsyncData(
        now.copyWith(
          items: now.items
              .map(
                (p) => p.id != postId
                    ? p
                    : p.copyWith(
                        markedHelpfulByMe: result.marked,
                        helpfulCount: result.helpfulCount,
                      ),
              )
              .toList(),
        ),
      );
    } on Object {
      state = AsyncData(before);
      rethrow;
    }
  }
}

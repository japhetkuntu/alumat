import 'package:freezed_annotation/freezed_annotation.dart';

part 'forum_models.freezed.dart';
part 'forum_models.g.dart';

@freezed
abstract class ForumCategory with _$ForumCategory {
  const factory ForumCategory({
    required String id,
    required String name,
    String? description,
    @Default(0) int sortOrder,
  }) = _ForumCategory;

  factory ForumCategory.fromJson(Map<String, dynamic> json) => _$ForumCategoryFromJson(json);
}

@freezed
abstract class ForumThread with _$ForumThread {
  const factory ForumThread({
    required String id,
    required String title,
    required DateTime createdAt,
    @Default('') String authorId,
    String? authorName,
    String? authorProfilePictureUrl,
    String? categoryId,
    String? categoryName,
    String? communityId,
    String? communityName,
    @Default(false) bool isPinned,
    @Default(false) bool isClosed,
    @Default(0) int replyCount,
    String? excerpt,
    DateTime? lastActivityAt,
    String? lastReplyByName,
  }) = _ForumThread;

  const ForumThread._();

  factory ForumThread.fromJson(Map<String, dynamic> json) => _$ForumThreadFromJson(json);

  String get author =>
      (authorName == null || authorName!.trim().isEmpty) ? 'A member' : authorName!;

  /// "1 reply", "4 replies".
  String get repliesLabel => '$replyCount ${replyCount == 1 ? 'reply' : 'replies'}';
}

@freezed
abstract class ForumPost with _$ForumPost {
  const factory ForumPost({
    required String id,
    required DateTime createdAt,
    @Default('') String threadId,
    @Default('') String authorId,
    String? authorName,
    String? authorProfilePictureUrl,
    @Default('') String content,
    @Default(0) int helpfulCount,
    @Default(false) bool markedHelpfulByMe,
  }) = _ForumPost;

  const ForumPost._();

  factory ForumPost.fromJson(Map<String, dynamic> json) => _$ForumPostFromJson(json);

  String get author => (authorName == null || authorName!.trim().isEmpty) ? 'Member' : authorName!;
}

/// How the thread list is sorted or narrowed, by the API's `filter` values.
enum ThreadSort {
  all(null, 'All'),
  recent('recent', 'Recent'),
  popular('popular', 'Popular'),
  unanswered('unanswered', 'Needs a reply'),
  pinned('pinned', 'Pinned');

  ThreadSort(this.apiValue, this.label);
  final String? apiValue;
  final String label;
}

/// What the thread list shows: a category, a sort and a search, any of them empty.
@immutable
class ThreadQuery {
  const ThreadQuery({
    this.categoryId,
    this.sort = ThreadSort.all,
    this.search = '',
    this.communityId,
  });

  final String? categoryId;
  final ThreadSort sort;
  final String search;

  /// A group's own threads instead of the whole forum.
  final String? communityId;

  ThreadQuery copyWith({Object? categoryId = _keep, ThreadSort? sort, String? search}) =>
      ThreadQuery(
        categoryId: identical(categoryId, _keep) ? this.categoryId : categoryId as String?,
        sort: sort ?? this.sort,
        search: search ?? this.search,
        communityId: communityId,
      );

  @override
  bool operator ==(Object other) =>
      other is ThreadQuery &&
      other.categoryId == categoryId &&
      other.sort == sort &&
      other.search == search &&
      other.communityId == communityId;

  @override
  int get hashCode => Object.hash(categoryId, sort, search, communityId);
}

const _keep = Object();

/// Ways to begin a thread, for people who have something to say but not the first line. As on the web, they only
/// fill the title.
const List<({String label, String title})> threadStarters = [
  (label: 'Introduce yourself', title: 'Hello, I am new here'),
  (label: 'Ask for advice', title: 'I would love some advice on '),
  (label: 'Share good news', title: 'Good news to share: '),
  (label: 'Looking for a recommendation', title: 'Can anyone recommend '),
];

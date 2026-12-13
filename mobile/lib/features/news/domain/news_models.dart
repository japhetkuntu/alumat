import 'package:freezed_annotation/freezed_annotation.dart';

part 'news_models.freezed.dart';
part 'news_models.g.dart';

@freezed
abstract class NewsPost with _$NewsPost {
  const factory NewsPost({
    required String id,
    required String title,
    required DateTime createdAt,
    @Default('') String content,
    @Default('') String category,
    @Default(false) bool isPinned,
    DateTime? publishedAt,
    String? authorName,
    String? communityName,
    @Default(<String>[]) List<String> imageUrls,
    @Default(<String>[]) List<String> youtubeVideoUrls,
  }) = _NewsPost;

  const NewsPost._();

  factory NewsPost.fromJson(Map<String, dynamic> json) => _$NewsPostFromJson(json);

  DateTime get date => publishedAt ?? createdAt;
  String? get coverImage => imageUrls.isEmpty ? null : imageUrls.first;

  /// The opening of the article as plain text, for lists.
  String get excerpt {
    final text = content
        .replaceAll(RegExp(r'<(br|/p|/li|/h\d)[^>]*>', caseSensitive: false), ' ')
        .replaceAll(RegExp('<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&#39;', "'")
        .replaceAll('&quot;', '"')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return text.length <= 160 ? text : '${text.substring(0, 157).trimRight()}…';
  }
}

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:material_ui/material_ui.dart';

part 'resource_models.freezed.dart';
part 'resource_models.g.dart';

/// A guide, file, video or link in the community's shared library.
@freezed
abstract class Resource with _$Resource {
  const factory Resource({
    required String id,
    required String title,
    required DateTime createdAt,
    @Default('') String category,
    @Default('') String type,
    String? description,
    String? externalUrl,
    String? fileUrl,
    String? bannerImageUrl,
    @Default(0) int downloadCount,
    String? communityId,
    String? communityName,
  }) = _Resource;

  const Resource._();

  factory Resource.fromJson(Map<String, dynamic> json) => _$ResourceFromJson(json);

  /// Where it opens: the link if there is one, else the file. Made absolute the way the web does.
  Uri? get uri {
    final raw = (externalUrl?.trim().isNotEmpty ?? false)
        ? externalUrl!.trim()
        : fileUrl?.trim() ?? '';
    if (raw.isEmpty) return null;
    final withScheme = RegExp('^[a-z][a-z0-9+.-]*://', caseSensitive: false).hasMatch(raw)
        ? raw
        : 'https://$raw';
    final uri = Uri.tryParse(withScheme);
    return uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty
        ? uri
        : null;
  }

  ResourceKind get kind => ResourceKind.of(type);

  /// The description as plain text, for lists.
  String get excerpt {
    final text = (description ?? '')
        .replaceAll(RegExp(r'<(br|/p|/li|/h\d)[^>]*>', caseSensitive: false), ' ')
        .replaceAll(RegExp('<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&#39;', "'")
        .replaceAll('&quot;', '"')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return text.length <= 140 ? text : '${text.substring(0, 137).trimRight()}…';
  }
}

/// What kind of thing a resource is, and the words and icon for opening it.
enum ResourceKind {
  pdf('PDF', Icons.picture_as_pdf_outlined, 'Open PDF'),
  document('Document', Icons.description_outlined, 'Open document'),
  file('File', Icons.insert_drive_file_outlined, 'Open file'),
  image('Image', Icons.image_outlined, 'View image'),
  video('Video', Icons.play_circle_outline, 'Watch video'),
  link('Link', Icons.link, 'Open link');

  ResourceKind(this.label, this.icon, this.action);

  final String label;
  final IconData icon;
  final String action;

  static ResourceKind of(String type) => values.firstWhere(
    (k) => k.label.toLowerCase() == type.trim().toLowerCase(),
    orElse: () => ResourceKind.link,
  );
}

/// The categories, in the web's order.
const resourceCategories = [
  'Career',
  'Professional',
  'Scholarship',
  'Technical',
  'General',
  'Other',
];

/// What the library shows: a category and a search, either of them empty.
@immutable
class ResourceQuery {
  const ResourceQuery({this.category, this.search = ''});

  final String? category;
  final String search;

  bool get isFiltered => category != null || search.isNotEmpty;

  ResourceQuery copyWith({Object? category = _keep, String? search}) => ResourceQuery(
    category: identical(category, _keep) ? this.category : category as String?,
    search: search ?? this.search,
  );

  @override
  bool operator ==(Object other) =>
      other is ResourceQuery && other.category == category && other.search == search;

  @override
  int get hashCode => Object.hash(category, search);
}

const _keep = Object();

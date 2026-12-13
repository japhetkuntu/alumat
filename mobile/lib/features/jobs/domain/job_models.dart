import 'package:freezed_annotation/freezed_annotation.dart';

part 'job_models.freezed.dart';
part 'job_models.g.dart';

/// A job, internship, scholarship or other opening on the community's board.
@freezed
abstract class Job with _$Job {
  const factory Job({
    required String id,
    required String title,
    required DateTime createdAt,
    @Default('') String company,
    @Default('') String location,
    @Default('') String type,
    String? description,
    String? applyUrl,
    DateTime? deadline,
    String? bannerImageUrl,
    String? communityId,
    String? communityName,
    List<int>? yearGroups,
  }) = _Job;

  const Job._();

  factory Job.fromJson(Map<String, dynamic> json) => _$JobFromJson(json);

  /// Whole days until the closing date (0 on the day itself, negative after); null with no closing date.
  int? daysLeft({DateTime? now}) {
    final d = deadline;
    if (d == null) return null;
    final today = _dateOnly(now ?? DateTime.now());
    return _dateOnly(d.toLocal()).difference(today).inDays;
  }

  /// The link to apply, made absolute the way the web does ("example.com/jobs" opens as https).
  Uri? get applyUri {
    final raw = applyUrl?.trim() ?? '';
    if (raw.isEmpty) return null;
    final withScheme = RegExp('^[a-z][a-z0-9+.-]*://', caseSensitive: false).hasMatch(raw)
        ? raw
        : 'https://$raw';
    final uri = Uri.tryParse(withScheme);
    return uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty
        ? uri
        : null;
  }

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

/// The kinds of opening, in the web's order. The board filters by the first nine; "Other" can only be suggested.
const jobTypes = [
  'Full-time',
  'Part-time',
  'Contract',
  'Internship',
  'Scholarship',
  'Mentorship',
  'Volunteering',
  'Business',
  'Partnership',
];
const List<String> suggestTypes = [...jobTypes, 'Other'];

/// What the board shows: a type, a search and a place, any of them empty.
@immutable
class JobQuery {
  const JobQuery({this.type, this.search = '', this.location = ''});

  final String? type;
  final String search;
  final String location;

  bool get isFiltered => type != null || search.isNotEmpty || location.isNotEmpty;

  JobQuery copyWith({Object? type = _keep, String? search, String? location}) => JobQuery(
    type: identical(type, _keep) ? this.type : type as String?,
    search: search ?? this.search,
    location: location ?? this.location,
  );

  @override
  bool operator ==(Object other) =>
      other is JobQuery &&
      other.type == type &&
      other.search == search &&
      other.location == location;

  @override
  int get hashCode => Object.hash(type, search, location);
}

const _keep = Object();

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

// Checks that every member API call the app makes is still in the API's OpenAPI document (docs/mobile-app-plan.md,
// B7). CI exports the document from the backend, then runs:
//
//   dart run tool/api_contract.dart <member-api.json>
//
// It finds calls written as `.get('events/$id')`, `.post<dynamic>('auth/login', ...)` and so on in lib/, and fails
// when a call's method and path are not in the document: an endpoint renamed or removed on the server, or a typo in
// the app. Parts of a path built from variables (`$id`, `${...}`) match any one segment.
import 'dart:convert';
import 'dart:io';

/// One HTTP call found in the app's source.
class ApiCall {
  const ApiCall(this.method, this.path, this.location);

  final String method;
  final String path;
  final String location;

  @override
  String toString() => '${method.toUpperCase()} $path  ($location)';
}

const _methods = {'get', 'post', 'put', 'patch', 'delete'};

// `.get(`, `.post<dynamic>(`, `.post<Map<String, dynamic>>(` followed by a string literal, across line breaks.
final _call = RegExp(
  r'''\.(get|post|put|patch|delete)\s*(?:<(?:[^<>()]|<[^<>()]*>)*>)?\(\s*(['"])(.*?)\2''',
  dotAll: true,
);

/// Every literal-path call in [source], with `file:line` locations.
List<ApiCall> callsIn(String source, String file) => [
  for (final m in _call.allMatches(source))
    ApiCall(
      m.group(1)!,
      m.group(3)!,
      '$file:${'\n'.allMatches(source.substring(0, m.start)).length + 1}',
    ),
];

/// The document's operations as `method -> paths`, with the `/api/v1/` prefix removed.
Map<String, List<List<String>>> operationsIn(Map<String, dynamic> spec) {
  final ops = <String, List<List<String>>>{};
  final paths = spec['paths'] as Map<String, dynamic>? ?? const {};
  for (final MapEntry(key: path, value: item) in paths.entries) {
    final relative = path.replaceFirst(RegExp('^/api/v[^/]+/'), '');
    for (final method in (item as Map<String, dynamic>).keys) {
      if (_methods.contains(method)) {
        (ops[method] ??= []).add(_segments(relative));
      }
    }
  }
  return ops;
}

List<String> _segments(String path) => path
    .split('?')
    .first
    .split('/')
    .where((s) => s.isNotEmpty)
    .map((s) => s.toLowerCase())
    .toList();

bool _isVariable(String segment) =>
    segment.contains(r'$') || (segment.startsWith('{') && segment.endsWith('}'));

/// Whether the document has [call]: same method, same number of segments, and each segment equal or a variable.
bool isDocumented(ApiCall call, Map<String, List<List<String>>> operations) {
  final wanted = _segments(call.path);
  for (final candidate in operations[call.method] ?? const <List<String>>[]) {
    if (candidate.length != wanted.length) continue;
    var same = true;
    for (var i = 0; i < wanted.length && same; i++) {
      same = wanted[i] == candidate[i] || _isVariable(wanted[i]) || _isVariable(candidate[i]);
    }
    if (same) return true;
  }
  return false;
}

/// The calls under [libDir] that [spec] doesn't have.
List<ApiCall> undocumentedCalls(
  Directory libDir,
  Map<String, dynamic> spec, {
  void Function(int checked)? onChecked,
}) {
  final operations = operationsIn(spec);
  final calls = <ApiCall>[
    for (final file in libDir.listSync(recursive: true).whereType<File>())
      if (file.path.endsWith('.dart') &&
          !file.path.endsWith('.g.dart') &&
          !file.path.endsWith('.freezed.dart'))
        ...callsIn(file.readAsStringSync(), file.path),
  ];
  onChecked?.call(calls.length);
  return [
    for (final c in calls)
      if (!isDocumented(c, operations)) c,
  ];
}

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln('Usage: dart run tool/api_contract.dart <member-api.json>');
    exit(64);
  }
  final spec = jsonDecode(File(args.single).readAsStringSync()) as Map<String, dynamic>;
  var checked = 0;
  final missing = undocumentedCalls(Directory('lib'), spec, onChecked: (n) => checked = n);
  if (missing.isEmpty) {
    stdout.writeln('All $checked API calls in the app are in the member API.');
    return;
  }
  stderr
    ..writeln('${missing.length} of $checked API calls are not in the member API:')
    ..writeln(missing.map((c) => '  $c').join('\n'));
  exit(1);
}

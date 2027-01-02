import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/api_clients.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Finds whose own domain this is (`alumni.school.edu`): a slug, or null when it is no institution's.
final Provider<Future<String?> Function(String domain)> domainOwnerProvider = Provider(
  (ref) =>
      (domain) => apiCall(
        () => ref
            .read(platformClientProvider)
            .get<dynamic>('portal-addresses/check', queryParameters: {'host': domain}),
        (data) => asMap(data)['slug'] as String?,
      ),
);

/// The communities that have chosen to be findable in the app, matching a search. An empty search
/// gives the first of them alphabetically. They have no id here: joining goes by slug.
// ignore: specify_nonobvious_property_types
final communitySearchProvider = FutureProvider.autoDispose.family<List<InstitutionSummary>, String>(
  (ref, query) => apiCall(
    () => ref
        .watch(platformClientProvider)
        .get<dynamic>('app/communities', queryParameters: {if (query.isNotEmpty) 'q': query}),
    (data) => [
      for (final row in (data as List<dynamic>? ?? const []).map(asMap))
        InstitutionSummary(
          id: '',
          slug: row['slug'] as String,
          name: row['name'] as String? ?? '',
          logoUrl: row['logoUrl'] as String?,
          primaryColorHex: row['primaryColorHex'] as String?,
        ),
    ],
  ),
  // A failed search shows its own "try again"; retrying behind it would make that flicker.
  retry: (_, _) => null,
);

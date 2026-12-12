import 'package:alumunion_app/core/api/member_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/misc.dart';

import 'helpers.dart';

/// A community's API with a little demo data, enough for every signed-in screen.
class FakeMemberServer {
  FakeMemberServer({this.disabledFeatures = const []}) {
    adapter = FakeAdapter(_handle);
  }

  final List<String> disabledFeatures;
  late final FakeAdapter adapter;

  /// Events the member has RSVP'd to. RSVPs sent through the app change it.
  final going = <String>{};

  static final DateTime _soon = DateTime.now().add(const Duration(days: 10));

  Override get override => memberApiProvider.overrideWithValue(
    MemberApi(
      Dio(BaseOptions(baseUrl: 'https://test.example/api/v1/'))..httpClientAdapter = adapter,
    ),
  );

  List<String> get paths => [for (final r in adapter.requests) '${r.method} ${r.path}'];

  static Map<String, Object?> paged(List<Object?> results) => {
    'pageIndex': 1,
    'pageSize': 20,
    'totalPages': 1,
    'totalCount': results.length,
    'results': results,
  };

  static final Map<String, Object?> event = {
    'id': 'ev1',
    'title': 'Homecoming Picnic',
    'startDate': _soon.toUtc().toIso8601String(),
    'venue': 'Campus Park',
    'description': '<p>Bring the family.</p>',
    'rsvpCount': 12,
    'capacity': 100,
    'status': 'Upcoming',
  };

  (int, Object?) _handle(RequestOptions r) {
    final path = r.path;
    return switch ((r.method, path)) {
      ('GET', 'public/institution/theme') => (200, ok({'disabledFeatures': disabledFeatures})),
      ('GET', 'auth/me') => (
        200,
        ok({
          'id': 'm1',
          'firstName': 'Ama',
          'lastName': 'Mensah',
          'email': 'ama@example.test',
          'graduationYear': 2020,
          'memberNumber': 'M-0042',
          'status': 'Active',
        }),
      ),
      ('GET', 'contributions/membership/status') => (
        200,
        ok({'isMembershipActive': true, 'isCurrentYearPaid': false}),
      ),
      ('GET', 'contributions/membership/current-unpaid') => (
        200,
        ok([
          {
            'id': 'c1',
            'title': '2026 Annual Dues',
            'amountPerMember': 150,
            'deadline': _soon.toUtc().toIso8601String(),
            'isMembershipCampaign': true,
          },
        ]),
      ),
      ('GET', 'contributions/summary') => (200, ok({'totalPaid': 450, 'totalPaidThisYear': 0})),
      ('GET', 'home/feed') => (
        200,
        ok({
          'items': [
            {
              'kind': 'MemberJoined',
              'personName': 'Kwesi Boateng',
              'personGraduationYear': 2020,
              'sameYearGroup': true,
              'occurredAt': DateTime.now().toUtc().toIso8601String(),
            },
          ],
        }),
      ),
      ('GET', 'events') => (
        200,
        ok(paged(r.queryParameters['status'] == 'Completed' ? [] : [event])),
      ),
      ('GET', 'events/ev1') => (200, ok({...event, 'rsvpCount': 12 + going.length})),
      ('GET', 'events/my-rsvps') => (
        200,
        ok([
          for (final id in going) {'id': 'r-$id', 'eventId': id, 'eventTitle': 'Homecoming Picnic'},
        ]),
      ),
      ('POST', 'events/rsvp') => (200, ok(going.add((r.data as Map)['eventId'] as String))),
      ('DELETE', 'events/ev1/rsvp') => (200, ok(going.remove('ev1'))),
      ('GET', 'news') => (
        200,
        ok(
          paged([
            {
              'id': 'n1',
              'title': 'New library wing opens',
              'content': '<p>The wing opens on Monday.</p>',
              'category': 'Campus',
              'createdAt': DateTime.now().toUtc().toIso8601String(),
            },
          ]),
        ),
      ),
      ('GET', 'directory') => (
        200,
        ok(
          paged([
            if ((r.queryParameters['search'] as String? ?? '').isEmpty ||
                'kwesi boateng'.contains((r.queryParameters['search'] as String).toLowerCase()))
              {
                'id': 'd1',
                'firstName': 'Kwesi',
                'lastName': 'Boateng',
                'graduationYear': 2020,
                'jobTitle': 'Engineer',
                'company': 'Ghana Water',
              },
          ]),
        ),
      ),
      ('GET', 'directory/suggestions') => (200, ok(<Object?>[])),
      _ => (404, {'code': 404, 'message': 'Not found: $path'}),
    };
  }
}

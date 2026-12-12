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

  /// Payments started through the app, as the bodies the app sent.
  final payments = <Map<String, Object?>>[];

  /// What the payment status check answers.
  String paymentStatus = 'Successful';

  /// The member's notifications; marking them read through the app changes them.
  final notifications = <Map<String, Object?>>[
    {
      'id': 'nt1',
      'title': 'Homecoming Picnic is in 10 days',
      'body': 'You said you are going.',
      'type': 'EventReminder',
      'isRead': false,
      'actionUrl': 'https://slug-a.example.test/events/ev1',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    },
    {
      'id': 'nt2',
      'title': 'Welcome to the community',
      'body': '',
      'type': 'General',
      'isRead': true,
      'createdAt': DateTime.now().subtract(const Duration(days: 3)).toUtc().toIso8601String(),
    },
  ];

  /// Notification switches, as last saved.
  Map<String, Object?> preferences = {
    'membershipReminders': true,
    'campaignAlerts': true,
    'eventReminders': true,
    'jobAlerts': true,
    'classNoteAlerts': true,
    'spotlightAlerts': true,
    'engagementMessages': true,
    'smsAlerts': false,
    'digestFrequency': 'Weekly',
  };

  /// Whether the member has paid this year's dues, which gives them a certificate.
  bool duesPaid = false;

  /// Set when the member deletes their account, with the confirmation they sent.
  String? deletedWith;

  /// The form fields of the last profile save.
  Map<String, String>? profileSaved;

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

  Map<String, Object?> _saveProfile(FormData form) {
    profileSaved = {for (final f in form.fields) f.key: f.value};
    return me;
  }

  static const Map<String, Object?> me = {
    'id': 'm1',
    'firstName': 'Ama',
    'lastName': 'Mensah',
    'email': 'ama@example.test',
    'graduationYear': 2020,
    'memberNumber': 'M-0042',
    'status': 'Active',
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

  static final Map<String, Object?> dues = {
    'id': 'c1',
    'title': '2026 Annual Dues',
    'amountPerMember': 150,
    'targetAmount': 15000,
    'deadline': _soon.toUtc().toIso8601String(),
    'status': 'Active',
    'isMembershipCampaign': true,
    'membershipYear': 2026,
    'paidCount': 40,
    'totalEligibleMembers': 100,
  };

  static final Map<String, Object?> fundraiser = {
    'id': 'f1',
    'title': 'Science Lab Fund',
    'amountPerMember': 50,
    'targetAmount': 60000,
    'collectedAmount': 15000,
    'deadline': _soon.toUtc().toIso8601String(),
    'status': 'Active',
    'description': '<p>New microscopes for the lab.</p>',
  };

  int _markRead(bool Function(Map<String, Object?>) which) {
    final hits = notifications.where(which).toList();
    for (final n in hits) {
      n['isRead'] = true;
    }
    return hits.length;
  }

  (int, Object?) _handle(RequestOptions r) {
    final path = r.path;
    return switch ((r.method, path)) {
      ('GET', 'public/institution/theme') => (200, ok({'disabledFeatures': disabledFeatures})),
      ('GET', 'auth/me') => (200, ok(me)),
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
      ('GET', 'campaigns') => (200, ok(paged([dues, fundraiser]))),
      ('GET', 'campaigns/c1') => (200, ok(dues)),
      ('GET', 'campaigns/f1') => (200, ok(fundraiser)),
      ('GET', 'contributions') => (
        200,
        ok(
          paged([
            if (duesPaid)
              {
                'id': 'p1',
                'campaignId': 'c1',
                'campaignTitle': '2026 Annual Dues',
                'amount': 150,
                'status': 'Successful',
                'createdAt': DateTime(2026, 2, 3).toUtc().toIso8601String(),
              },
          ]),
        ),
      ),
      ('GET', 'notifications') => (200, ok(paged(notifications))),
      ('GET', 'notifications/unread-count') => (
        200,
        ok(notifications.where((n) => n['isRead'] != true).length),
      ),
      ('PUT', 'notifications/read-all') => (200, ok(_markRead((_) => true))),
      ('PUT', final p) when p.startsWith('notifications/') && p.endsWith('/read') => (
        200,
        ok(_markRead((n) => n['id'] == p.split('/')[1])),
      ),
      ('GET', 'notificationpreferences') => (200, ok(preferences)),
      ('PUT', 'notificationpreferences') => (
        200,
        ok(preferences = (r.data as Map).cast<String, Object?>()),
      ),
      ('PUT', 'auth/me') => (200, ok(_saveProfile(r.data as FormData))),
      ('POST', 'auth/me/delete') => (
        200,
        ok(deletedWith = (r.data as Map)['confirmation'] as String?),
      ),
      ('POST', 'contributions/paystack/initiate' || 'contributions/membership/renew') => (
        200,
        // No checkout address: the app goes straight to confirming, which is what a widget test can show.
        ok({
          'reference': 'ref-${payments.length}',
          'unused': payments.add({'path': path, ...(r.data as Map).cast()}),
        }),
      ),
      ('GET', final p) when p.startsWith('contributions/paystack/status/') => (
        200,
        ok({'reference': p.split('/').last, 'status': paymentStatus}),
      ),
      _ => (404, {'code': 404, 'message': 'Not found: $path'}),
    };
  }
}

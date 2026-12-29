import 'dart:convert';

import 'package:alumunion_app/core/api/member_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/misc.dart';

import 'helpers.dart';

/// A community's API with a little demo data, enough for every signed-in screen.
class FakeMemberServer {
  FakeMemberServer({this.disabledFeatures = const [], this.graduationYearMode, this.rewrite}) {
    adapter = FakeAdapter((r) {
      final (status, body) = _handle(r);
      return (status, rewrite == null ? body : rewrite!(body));
    });
  }

  /// Changes every answer on its way out, for tests that need unusual data everywhere at once.
  final Object? Function(Object? body)? rewrite;

  final List<String> disabledFeatures;

  /// The community's year setting ('Required', 'Optional' or 'Off'); left out, the app assumes years are on.
  final String? graduationYearMode;
  late final FakeAdapter adapter;

  /// Events the member has RSVP'd to. RSVPs sent through the app change it.
  final going = <String>{};

  /// Campaigns the member has paid or given to.
  final paidCampaigns = <String>{};

  /// Payments started through the app, as the bodies the app sent.
  final payments = <Map<String, Object?>>[];

  /// What the payment status check answers.
  String paymentStatus = 'Successful';

  /// Paystack's page for a payment. Null, so a widget test goes straight to confirming.
  String? checkoutUrl;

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

  /// Added to the year's dues, such as a monthly price, and to the ways the member can pay them.
  Map<String, Object?> duesExtras = {};
  Map<String, Object?> duesOptions = {};

  /// Set when the member deletes their account, with the confirmation they sent.
  String? deletedWith;

  /// The form fields of the last profile save.
  Map<String, String>? profileSaved;

  /// Forum threads, newest first. Threads started through the app join it.
  final threads = <Map<String, Object?>>[
    {
      'id': 't1',
      'title': 'Advice on moving into mine planning',
      'categoryId': 'cat1',
      'categoryName': 'Careers',
      'authorId': 'd1',
      'authorName': 'Kwesi Boateng',
      'excerpt': 'I have five years in operations and want to move across.',
      'replyCount': 2,
      'lastReplyByName': 'Ama Mensah',
      'createdAt': DateTime.now().subtract(const Duration(days: 2)).toUtc().toIso8601String(),
      'lastActivityAt': DateTime.now().subtract(const Duration(hours: 3)).toUtc().toIso8601String(),
    },
    {
      'id': 't2',
      'title': 'Who is going to homecoming?',
      'categoryId': 'cat2',
      'categoryName': 'General',
      'authorId': 'd2',
      'authorName': 'Efua Asante',
      'replyCount': 0,
      'createdAt': DateTime.now().subtract(const Duration(hours: 5)).toUtc().toIso8601String(),
    },
  ];

  /// Each thread's posts: the opening post, then the replies.
  late final posts = <String, List<Map<String, Object?>>>{
    't1': [
      _post(
        'p1',
        'd1',
        'Kwesi Boateng',
        'I have five years in operations and want to move across. Where do I start?',
      ),
      _post(
        'p2',
        'd3',
        'Yaw Darko',
        'Take the short course on mine planning software first.',
        helpful: 3,
      ),
      _post(
        'p3',
        'member-a',
        'Ama Mensah',
        'I made the same move in 2022. Happy to talk.',
        helpful: 1,
      ),
    ],
    't2': [_post('p4', 'd2', 'Efua Asante', 'Planning a group from the 2015 class.')],
  };

  /// The query of every thread list the app asked for.
  final threadQueries = <Map<String, dynamic>>[];

  /// Reports the app sent, as their bodies.
  final reports = <Map<String, Object?>>[];

  /// Members the member blocked. Like the real server, the forum hides what they wrote.
  final blocked = <String>{};

  /// Groups, with the member's standing in each. Joining and leaving through the app change them.
  /// g1: the member leads it. g2: a leader has to approve. g3: lets people straight in.
  final groups = <Map<String, Object?>>[
    {
      'id': 'g1',
      'name': 'Kumasi Chapter',
      'kind': 'Chapter',
      'description': '<p>Old students living in and around Kumasi.</p><p>Monthly meet-ups at Golden Tulip and site visits to Obuasi.</p>',
      'coverImageUrl': 'https://images.unsplash.com/photo-1529156069898-49953e39b3ac?auto=format&fit=crop&w=1200&q=70',
      'memberCount': 2,
      'myStatus': 'Approved',
      'myRole': 'Leader',
    },
    {
      'id': 'g2',
      'name': 'Women in Mining',
      'kind': 'Committee',
      'description':
          'Alumnae in mining and engineering. We pair final-year women students with mentors.',
      'coverImageUrl': 'https://images.unsplash.com/photo-1551836022-d5d88e9218df?auto=format&fit=crop&w=1200&q=70',
      'memberCount': 14,
    },
    {
      'id': 'g3',
      'name': 'Football Team',
      'kind': 'Team',
      'description': 'Five-a-side every Saturday at 7am at the UMaT Sports Complex.',
      'coverImageUrl': 'https://images.unsplash.com/photo-1574629810360-7efbbe195018?auto=format&fit=crop&w=1200&q=70',
      'memberCount': 1,
    },
  ];

  /// Approved members of each group, by group id.
  final groupMembers = <String, List<Map<String, Object?>>>{
    'g1': [
      {'memberId': 'member-a', 'name': 'Ama Mensah', 'role': 'Leader'},
      {'memberId': 'd1', 'name': 'Kwesi Boateng', 'role': 'Member'},
    ],
  };

  /// Requests waiting in groups the member leads.
  final joinRequests = <Map<String, Object?>>[
    {
      'membershipId': 'm-d2',
      'memberId': 'd2',
      'memberName': 'Efua Asante',
      'requestedAt': DateTime.now().subtract(const Duration(hours: 2)).toUtc().toIso8601String(),
    },
  ];

  (int, Object?) _groups(RequestOptions r) {
    final parts = r.path.split('/');
    Map<String, Object?> group(String id) =>
        groups.firstWhere((g) => g['id'] == id, orElse: () => {});
    switch ((r.method, parts.skip(1).toList())) {
      case ('GET', []):
        return (200, ok(groups));
      case ('GET', [final id]):
        final g = group(id);
        return g.isEmpty ? (404, {'code': 404, 'message': 'Community not found'}) : (200, ok(g));
      case ('POST', [final id, 'join']):
        final g = group(id);
        final straightIn = id == 'g3';
        g['myStatus'] = straightIn ? 'Approved' : 'Pending';
        if (straightIn) {
          g['myRole'] = 'Member';
          g['memberCount'] = (g['memberCount']! as int) + 1;
        }
        return (201, ok({}));
      case ('DELETE', [final id, 'membership']):
        final g = group(id);
        if (g['myStatus'] == 'Approved') g['memberCount'] = (g['memberCount']! as int) - 1;
        g
          ..remove('myStatus')
          ..remove('myRole');
        return (200, ok({}));
      case ('GET', [final id, 'members']):
        return (200, ok(groupMembers[id] ?? const []));
      case ('GET', [_, 'join-requests']):
        return (200, ok(joinRequests));
      case ('POST', [final id, 'join-requests', final mid, final decision]):
        final req = joinRequests.firstWhere((j) => j['membershipId'] == mid);
        joinRequests.remove(req);
        if (decision == 'approve') {
          groupMembers[id]!.add({
            'memberId': req['memberId'],
            'name': req['memberName'],
            'role': 'Member',
          });
          group(id)['memberCount'] = (group(id)['memberCount']! as int) + 1;
        }
        return (200, ok({}));
      case ('DELETE', [final id, 'members', final mid]):
        groupMembers[id]!.removeWhere((m) => m['memberId'] == mid);
        group(id)['memberCount'] = (group(id)['memberCount']! as int) - 1;
        return (200, ok({}));
    }
    return (404, {'code': 404, 'message': 'Not found'});
  }

  /// The member's introductions. Each carries its own messages; asking, answering and chatting change them.
  final intros = <Map<String, Object?>>[
    {
      'id': 'i1',
      'status': 'Accepted',
      'mine': true,
      'other': {
        'id': 'd4',
        'name': 'Esther Dogbe',
        'graduationYear': 2016,
        'headline': 'Mine Planning Engineer at Gold Fields Ghana',
        'photoUrl': 'https://images.unsplash.com/photo-1611432579402-7037e3e2c1e4?auto=format&fit=crop&w=400&q=70',
      },
      'reason': "I'm looking at moving from operations into mine planning and would value twenty minutes of your advice.",
      'createdAt': _ago(const Duration(days: 6)),
      'unread': true,
      'otherReadAt': _ago(const Duration(hours: 1)),
      'messages': <Map<String, Object?>>[
        {
          'id': 'msg1',
          'mine': false,
          'body': 'Hi Ama, happy to help. Mine planning was the best move I made. What are you doing at the moment?',
          'createdAt': _ago(const Duration(days: 5, hours: 20)),
        },
        {
          'id': 'msg2',
          'mine': true,
          'body': "I'm a shift supervisor in the pit at Tarkwa. I want to be closer to the long-range decisions.",
          'createdAt': _ago(const Duration(days: 5, hours: 19)),
        },
        {
          'id': 'msg3',
          'mine': false,
          'body': "Thursday at 7pm works. I'll send you a short reading list before then.",
          'createdAt': _ago(const Duration(minutes: 50)),
        },
      ],
    },
    {
      'id': 'i2',
      'status': 'Pending',
      'mine': false,
      'other': {
        'id': 'd2',
        'name': 'Efua Asante',
        'graduationYear': 2017,
        'headline': 'Software Engineer at Hubtel',
        'photoUrl': 'https://images.unsplash.com/photo-1563132337-f159f484226c?auto=format&fit=crop&w=400&q=70',
      },
      'reason': "I'm building a small tool for tracking haul-truck maintenance. Could I ask how mine sites log this today?",
      'createdAt': _ago(const Duration(hours: 5)),
      'messages': <Map<String, Object?>>[],
    },
    {
      'id': 'i3',
      'status': 'Ended',
      'mine': false,
      'endedByMe': true,
      'other': {
        'id': 'd3',
        'name': 'Yaw Darko',
        'graduationYear': 2015,
        'headline': 'Accountant at GCB Bank',
      },
      'reason': "I'm putting together a list of alumni accountants for a mentoring scheme.",
      'createdAt': _ago(const Duration(days: 60)),
      'messages': <Map<String, Object?>>[
        {
          'id': 'msg4',
          'mine': true,
          'body': "I've asked two friends to request an introduction to you here. All the best with the scheme.",
          'createdAt': _ago(const Duration(days: 45)),
        },
      ],
    },
  ];

  static String _ago(Duration d) => DateTime.now().subtract(d).toUtc().toIso8601String();

  Map<String, Object?> _introItem(Map<String, Object?> i) {
    final messages = (i['messages']! as List).cast<Map<String, Object?>>();
    final last = messages.isEmpty ? null : messages.last;
    return {
      for (final e in i.entries)
        if (e.key != 'messages') e.key: e.value,
      'condition': blocked.contains((i['other']! as Map)['id'])
          ? 'blocked'
          : i['status'] == 'Ended'
          ? 'ended'
          : 'open',
      'lastMessagePreview': last?['body'],
      'lastMessageAt': last?['createdAt'],
      'lastMessageMine': last?['mine'] ?? false,
    };
  }

  (int, Object?) _introductions(RequestOptions r) {
    final parts = r.path.split('/').skip(1).toList();
    Map<String, Object?>? find(String id) => intros.where((i) => i['id'] == id).firstOrNull;
    bool inBox(Map<String, Object?> i, String box) {
      final open = i['status'] == 'Accepted' && !blocked.contains((i['other']! as Map)['id']);
      return switch (box) {
        'chats' => open,
        'archived' => (i['status'] == 'Accepted' || i['status'] == 'Ended') && !open,
        'incoming' => i['status'] == 'Pending' && i['mine'] != true,
        'sent' => i['status'] == 'Pending' && i['mine'] == true,
        _ => false,
      };
    }

    switch ((r.method, parts)) {
      case ('GET', []):
        final box = r.queryParameters['box'] as String? ?? 'chats';
        final q = (r.queryParameters['q'] as String? ?? '').toLowerCase();
        return (
          200,
          ok({
            'items': [
              for (final i in intros)
                if (inBox(i, box) &&
                    ((i['other']! as Map)['name'] as String).toLowerCase().contains(q))
                  _introItem(i),
            ],
            'nextCursor': null,
          }),
        );
      case ('GET', ['summary']):
        return (
          200,
          ok({
            'unreadChats': intros.where((i) => inBox(i, 'chats') && i['unread'] == true).length,
            'incomingRequests': intros.where((i) => inBox(i, 'incoming')).length,
            'archivedChats': intros.where((i) => inBox(i, 'archived')).length,
          }),
        );
      case ('GET', ['with', final memberId]):
        final i = intros.lastWhere(
          (i) => (i['other']! as Map)['id'] == memberId && i['status'] != 'Withdrawn',
          orElse: () => {},
        );
        final state = blocked.contains(memberId)
            ? 'blocked'
            : i.isEmpty
            ? 'none'
            : switch (i['status']) {
                'Pending' => i['mine'] == true ? 'pending' : 'incoming',
                'Accepted' => 'connected',
                'Ended' => i['endedByMe'] == true ? 'resumable' : 'reconnectable',
                _ => 'none',
              };
        return (200, ok({'state': state, 'introductionId': i['id'], 'askedAt': i['createdAt']}));
      case ('POST', []):
        final body = (r.data as Map).cast<String, Object?>();
        final memberId = body['memberId']! as String;
        intros.add({
          'id': 'i${intros.length + 1}',
          'status': 'Pending',
          'mine': true,
          'other': {'id': memberId, 'name': _people[memberId] ?? 'Kwesi Boateng'},
          'reason': body['reason'],
          'createdAt': _ago(Duration.zero),
          'messages': <Map<String, Object?>>[],
        });
        return (201, ok({'state': 'pending', 'introductionId': 'i${intros.length}'}));
      case ('GET', [final id]):
        final i = find(id);
        if (i == null) return (404, {'code': 404, 'message': 'Introduction not found'});
        i['unread'] = false;
        final after = DateTime.tryParse(r.queryParameters['after'] as String? ?? '');
        final messages = (i['messages']! as List).cast<Map<String, Object?>>();
        final item = _introItem(i);
        return (
          200,
          ok({
            'item': item,
            'canSend': inBox(i, 'chats'),
            'messages': [
              for (final m in messages)
                if (after == null || DateTime.parse(m['createdAt']! as String).isAfter(after)) m,
            ],
            'otherReadAt': i['otherReadAt'],
          }),
        );
      case ('POST', [final id, final action]):
        final i = find(id)!;
        switch (action) {
          case 'accept':
            i['status'] = 'Accepted';
            return (200, ok({'introductionId': id}));
          case 'decline':
            i['status'] = 'Declined';
          case 'withdraw':
            i['status'] = 'Withdrawn';
          case 'end':
            i
              ..['status'] = 'Ended'
              ..['endedByMe'] = true;
          case 'resume':
            i
              ..['status'] = 'Accepted'
              ..['endedByMe'] = false;
          case 'messages':
            final m = {
              'id': 'msg-${DateTime.now().microsecondsSinceEpoch}',
              'mine': true,
              'body': (r.data as Map)['body'],
              'createdAt': _ago(Duration.zero),
            };
            (i['messages']! as List).add(m);
            return (201, ok(m));
          case 'report':
            reports.add({'entityType': 'Introduction', 'entityId': id, ...(r.data as Map).cast()});
        }
        return (200, ok({}));
    }
    return (404, {'code': 404, 'message': 'Not found'});
  }

  /// Mentors, the member's own mentor profile (null until they apply) and requests both ways.
  final mentors = <Map<String, Object?>>[
    {
      'id': 'mp1',
      'memberId': 'member-emmanuel',
      'memberName': 'Emmanuel Eshun',
      'memberProfilePictureUrl': 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?auto=format&fit=crop&w=400&q=70',
      'area': 'Mine planning and ventilation',
      'bio': 'Twelve years in underground gold, now senior mine planner. I help graduates through their first two years on site.',
      'maxMentees': 3,
      'currentMenteeCount': 1,
      'status': 'Approved',
      'createdAt': '2026-05-01T09:00:00Z',
    },
    {
      'id': 'mp2',
      'memberId': 'member-ruth',
      'memberName': 'Ruth Cudjoe',
      'memberProfilePictureUrl': 'https://images.unsplash.com/photo-1531727991582-cfd25ce79613?auto=format&fit=crop&w=400&q=70',
      'area': 'GIS and remote sensing careers',
      'bio':
          'I run a geospatial consultancy in Accra doing land-use mapping for district assemblies.',
      'maxMentees': 4,
      'currentMenteeCount': 1,
      'status': 'Approved',
      'createdAt': '2026-06-01T09:00:00Z',
    },
    {
      'id': 'mp3',
      'memberId': 'member-afia',
      'memberName': 'Afia Mensah',
      'memberProfilePictureUrl': 'https://images.unsplash.com/photo-1573497019940-1c28c88b4f3e?auto=format&fit=crop&w=400&q=70',
      'area': 'Environmental and social safeguards',
      'bio': 'Safeguards lead on donor-funded projects.',
      'maxMentees': 2,
      'currentMenteeCount': 1,
      'status': 'Approved',
      'createdAt': '2026-03-01T09:00:00Z',
    },
  ];
  Map<String, Object?>? myMentorProfile;
  final mentorshipRequests = <Map<String, Object?>>[
    {
      'id': 'mr1',
      'mentorProfileId': 'mp3',
      'mentorProfileName': 'Afia Mensah',
      'mentorProfilePictureUrl': 'https://images.unsplash.com/photo-1573497019940-1c28c88b4f3e?auto=format&fit=crop&w=400&q=70',
      'menteeId': 'member-a',
      'area': 'Moving into ESIA consulting',
      'message': 'I would value your view on the certifications that matter.',
      'status': 'Accepted',
      'createdAt': DateTime.now().subtract(const Duration(days: 20)).toUtc().toIso8601String(),
      'contactLinkedInUrl': 'https://www.linkedin.com/in/afia-mensah-esg',
      'contactPhoneNumber': '+233 24 655 0192',
    },
  ];
  final incomingMentorship = <Map<String, Object?>>[
    {
      'id': 'mi1',
      'mentorProfileId': 'mine',
      'menteeId': 'member-esi',
      'menteeName': 'Esi Sarpong',
      'menteeProfilePictureUrl': 'https://images.unsplash.com/photo-1563132337-f159f484226c?auto=format&fit=crop&w=400&q=70',
      'area': 'Writing my first EIA report',
      'message': 'Could you look at how I am structuring the baseline chapter?',
      'status': 'Pending',
      'createdAt': DateTime.now().subtract(const Duration(hours: 20)).toUtc().toIso8601String(),
    },
  ];

  (int, Object?) _mentorship(RequestOptions r) {
    final parts = r.path.split('/').skip(1).toList();
    final body = r.data is Map
        ? (r.data as Map).cast<String, Object?>()
        : const <String, Object?>{};
    switch ((r.method, parts)) {
      case ('GET', ['mentors']):
        final q = (r.queryParameters['search'] as String? ?? '').toLowerCase();
        return (
          200,
          ok(
            paged(
              mentors
                  .where((m) => (m['currentMenteeCount']! as int) < (m['maxMentees']! as int))
                  .where(
                    (m) => q.isEmpty || '${m['memberName']} ${m['area']}'.toLowerCase().contains(q),
                  )
                  .toList(),
            ),
          ),
        );
      case ('GET', ['mentor-profile', 'mine']):
        final mine = myMentorProfile;
        return mine == null
            ? (404, {'code': 404, 'message': "You don't have a mentor profile"})
            : (200, ok(mine));
      case ('POST', ['mentor-profile']):
        myMentorProfile = {
          'id': 'mine',
          'memberId': 'member-a',
          'memberName': 'Ama Mensah',
          ...body,
          'currentMenteeCount': 0,
          'status': 'Pending',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        };
        return (201, ok({}));
      case ('POST', ['requests']):
        final mentor = mentors.firstWhere((m) => m['id'] == body['mentorProfileId']);
        mentorshipRequests.insert(0, {
          'id': 'mr${mentorshipRequests.length + 1}',
          'mentorProfileId': mentor['id'],
          'mentorProfileName': mentor['memberName'],
          'mentorProfilePictureUrl': mentor['memberProfilePictureUrl'],
          'menteeId': 'member-a',
          'area': body['area'],
          'message': body['message'],
          'status': 'Pending',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        });
        return (201, ok({}));
      case ('GET', ['requests', 'mine']):
        return (200, ok(paged(mentorshipRequests)));
      case ('GET', ['requests', 'incoming']):
        return myMentorProfile == null
            ? (404, {'code': 404, 'message': "You don't have a mentor profile"})
            : (200, ok(paged(incomingMentorship)));
      case ('PUT', ['requests', final id, final decision]):
        final req = incomingMentorship.firstWhere((m) => m['id'] == id);
        req['status'] = decision == 'accept' ? 'Accepted' : 'Rejected';
        if (decision == 'accept') {
          myMentorProfile!['currentMenteeCount'] =
              (myMentorProfile!['currentMenteeCount']! as int) + 1;
        }
        return (200, ok({}));
    }
    return (404, {'code': 404, 'message': 'Not found'});
  }

  /// Polls the member can see, keyed by id, and the ballots the app sent.
  final ballots = <String, List<Map<String, Object?>>>{};
  final pollDetails = <String, Map<String, Object?>>{
    'p1': {
      'id': 'p1',
      'title': '2027 National Executive Election',
      'description': 'Choose the association officers for the next two years.',
      'state': 'Open',
      'opensAt': DateTime.now().subtract(const Duration(days: 2)).toUtc().toIso8601String(),
      'closesAt': DateTime.now().add(const Duration(days: 5)).toUtc().toIso8601String(),
      'audience': 'Everyone',
      'hasVoted': false,
      'canVote': true,
      'resultsVisible': false,
      'positions': <Map<String, Object?>>[
        {
          'id': 'pos-president',
          'title': 'President',
          'description': 'Leads the executive.',
          'isYesNo': false,
          'aspirants': <Map<String, Object?>>[
            {
              'id': 'a-kwesi',
              'name': 'Kwesi Boateng',
              'details': 'Plant metallurgist and two-term branch chair in Tarkwa.',
              'photoUrl': 'https://images.unsplash.com/photo-1615813967515-e1838c1c5116?auto=format&fit=crop&w=400&q=70',
            },
            {
              'id': 'a-adwoa',
              'name': 'Adwoa Bonsu',
              'details': 'Runs a mining equipment supply business in Tarkwa.',
              'photoUrl': 'https://images.unsplash.com/photo-1507152832244-10d45c7eda57?auto=format&fit=crop&w=400&q=70',
            },
          ],
        },
        {
          'id': 'pos-treasurer',
          'title': 'Treasurer',
          'isYesNo': true,
          'aspirants': <Map<String, Object?>>[
            {
              'id': 'a-afia',
              'name': 'Afia Mensah',
              'details': 'Ten years of donor-fund reporting.',
              'photoUrl': 'https://images.unsplash.com/photo-1573497019940-1c28c88b4f3e?auto=format&fit=crop&w=400&q=70',
            },
          ],
        },
      ],
    },
    'p2': {
      'id': 'p2',
      'title': 'Constitution amendment: two-year executive terms',
      'state': 'Closed',
      'opensAt': '2026-11-20T08:00:00Z',
      'closesAt': '2026-11-27T08:00:00Z',
      'audience': 'Everyone',
      'hasVoted': true,
      'votedAt': '2026-11-21T10:30:00Z',
      'canVote': false,
      'resultsVisible': true,
      'positions': <Map<String, Object?>>[
        {
          'id': 'pos-terms',
          'title': 'Adopt two-year terms?',
          'isYesNo': true,
          'aspirants': <Map<String, Object?>>[
            {'id': 'a-terms', 'name': 'Amendment 4: two-year terms'},
          ],
        },
      ],
    },
    'p3': {
      'id': 'p3',
      'title': 'Class of 2020 representative',
      'state': 'Scheduled',
      'opensAt': DateTime.now().add(const Duration(days: 3)).toUtc().toIso8601String(),
      'closesAt': DateTime.now().add(const Duration(days: 10)).toUtc().toIso8601String(),
      'audience': 'Class of 2020',
      'hasVoted': false,
      'canVote': false,
      'resultsVisible': false,
      'positions': <Map<String, Object?>>[
        {
          'id': 'pos-rep',
          'title': 'Class representative',
          'isYesNo': false,
          'aspirants': <Map<String, Object?>>[
            {
              'id': 'a-esther',
              'name': 'Esther Dogbe',
              'details': 'Environmental officer in Obuasi.',
              'photoUrl': 'https://images.unsplash.com/photo-1611432579402-7037e3e2c1e4?auto=format&fit=crop&w=400&q=70',
            },
            {'id': 'a-samuel', 'name': 'Samuel Boateng'},
          ],
        },
      ],
    },
  };

  (int, Object?) _polls(RequestOptions r) {
    final parts = r.path.split('/').skip(1).toList();
    Map<String, Object?> summary(Map<String, Object?> p) => {
      for (final k in [
        'id',
        'title',
        'description',
        'state',
        'opensAt',
        'closesAt',
        'audience',
        'hasVoted',
        'resultsVisible',
      ])
        k: p[k],
      'positionCount': (p['positions']! as List).length,
    };
    switch ((r.method, parts)) {
      case ('GET', []):
        return (200, ok([for (final p in pollDetails.values) summary(p)]));
      case ('GET', [final id]):
        final p = pollDetails[id];
        return p == null ? (404, {'code': 404, 'message': 'Poll not found'}) : (200, ok(p));
      case ('POST', [final id, 'vote']):
        final p = pollDetails[id]!;
        if (p['hasVoted'] == true) {
          return (409, {'code': 409, 'message': 'You have already voted in this poll.'});
        }
        ballots[id] = [for (final c in (r.data as Map)['choices'] as List) (c as Map).cast()];
        p
          ..['hasVoted'] = true
          ..['canVote'] = false
          ..['votedAt'] = DateTime.now().toUtc().toIso8601String();
        return (200, ok({}));
      case ('GET', ['p2', 'results']):
        return (
          200,
          ok({
            'pollId': 'p2',
            'title': 'Constitution amendment: two-year executive terms',
            'state': 'Closed',
            'voted': 97,
            'eligible': 150,
            'positions': [
              {
                'positionId': 'pos-terms',
                'title': 'Adopt two-year terms?',
                'isYesNo': true,
                'totalVotes': 83,
                'abstained': 14,
                'options': <Object?>[],
                'yes': 55,
                'no': 28,
                'passed': true,
                'tied': false,
              },
            ],
          }),
        );
    }
    return (404, {'code': 404, 'message': 'Not found'});
  }

  /// The query of every job list the app asked for, and the openings members suggested.
  final resourceQueries = <Map<String, dynamic>>[];

  static final resources = <Map<String, Object?>>[
    {
      'id': 'r1',
      'title': 'Environmental, Health and Safety Guidelines for Mining',
      'description': 'The World Bank Group reference for mine sites: dust, tailings, water and blasting safety.',
      'category': 'Technical',
      'type': 'PDF',
      'fileUrl': 'https://www.ifc.org/content/dam/ifc/doc/2000/2007-mining-ehs-guidelines-en.pdf',
      'bannerImageUrl': 'https://images.unsplash.com/photo-1503387762-592deb58ef4e',
      'downloadCount': 214,
      'createdAt': '2026-11-01T09:00:00Z',
    },
    {
      'id': 'r2',
      'title': 'Before your interview: body language',
      'description': 'A TED talk the careers committee shares with every final-year class.',
      'category': 'Career',
      'type': 'Video',
      'externalUrl': 'https://www.youtube.com/watch?v=Ks-_Mh1QhMc',
      'downloadCount': 129,
      'createdAt': '2026-11-20T09:00:00Z',
    },
    {
      'id': 'r3',
      'title': "Commonwealth Master's Scholarships",
      'description': "Fully funded one-year master's degrees in the UK.",
      'category': 'Scholarship',
      'type': 'Link',
      'externalUrl': 'cscuk.fcdo.gov.uk/scholarships',
      'downloadCount': 0,
      'communityId': 'g1',
      'communityName': 'Women in Mining',
      'createdAt': '2026-11-25T09:00:00Z',
    },
    {
      'id': 'r4',
      'title': 'Chapter constitution draft',
      'category': 'General',
      'type': 'Document',
      'downloadCount': 1,
      'createdAt': '2026-11-26T09:00:00Z',
    },
  ];

  (int, Object?) _resources(RequestOptions r) {
    final parts = r.path.split('/');
    switch ((r.method, parts.skip(1).toList())) {
      case ('GET', []):
        resourceQueries.add(Map.of(r.queryParameters));
        final category = r.queryParameters['category'] as String?;
        final search = (r.queryParameters['search'] as String? ?? '').toLowerCase();
        return (
          200,
          ok(
            paged(
              resources
                  .where((x) => category == null || x['category'] == category)
                  .where((x) => search.isEmpty || '${x['title']}'.toLowerCase().contains(search))
                  .toList(),
            ),
          ),
        );
      case ('GET', [final id]):
        final item = resources.where((x) => x['id'] == id).firstOrNull;
        return item == null
            ? (404, {'code': 404, 'message': 'Resource not found'})
            : (200, ok(item));
      case ('POST', [final id, 'download']):
        final item = resources.where((x) => x['id'] == id).firstOrNull;
        return item == null
            ? (404, {'code': 404, 'message': 'Resource not found'})
            : (200, ok(null));
    }
    return (404, {'code': 404, 'message': 'Not found: ${r.path}'});
  }

  /// Year groups as the server ranks them. 2020 is the member's own; 2012's total is withheld (too few givers).
  List<Map<String, Object?>> leaderboard = [
    {
      'yearGroup': 2016,
      'totalMembers': 7,
      'membershipPaidCount': 5,
      'membershipRate': 71.4,
      'totalContributed': 1050,
      'eventAttendanceCount': 8,
    },
    {
      'yearGroup': 2018,
      'totalMembers': 13,
      'membershipPaidCount': 9,
      'membershipRate': 69.2,
      'totalContributed': 2550,
      'eventAttendanceCount': 14,
    },
    {
      'yearGroup': 2020,
      'totalMembers': 13,
      'membershipPaidCount': 8,
      'membershipRate': 61.5,
      'totalContributed': 2200,
      'eventAttendanceCount': 1,
    },
    {
      'yearGroup': 2012,
      'totalMembers': 1,
      'membershipPaidCount': 0,
      'membershipRate': 0,
      'totalContributed': null,
      'eventAttendanceCount': 0,
    },
  ];

  /// Addresses the member invited, as the server received them.
  final invitesSent = <String>[];

  ReferralFixture referralInfo = const ReferralFixture(points: 35, rank: 3);

  final _myReferrals = <Map<String, Object?>>[
    {
      'id': 'r1',
      'referredEmail': 'yaw.darko@example.com',
      'status': 'Pending',
      'createdAt': '2026-12-11T09:00:00Z',
    },
    {
      'id': 'r2',
      'referredEmail': 'musa.osei@example.com',
      'referredMemberId': 'dir-22',
      'referredMemberName': 'Musa Osei',
      'status': 'Registered',
      'createdAt': '2026-10-30T09:00:00Z',
    },
    {
      'id': 'r3',
      'referredEmail': 'kwesi.boateng@example.com',
      'referredMemberId': 'dir-4',
      'referredMemberName': 'Kwesi Boateng',
      'status': 'MembershipPaid',
      'createdAt': '2026-10-22T09:00:00Z',
    },
  ];

  List<Map<String, Object?>> referrers = [
    {
      'rank': 1,
      'memberId': 'dir-130',
      'name': 'Esther Dogbe',
      'points': 60,
      'totalReferrals': 3,
      'membershipPaidReferrals': 2,
    },
    {
      'rank': 2,
      'memberId': 'dir-30',
      'name': 'Emmanuel Eshun',
      'points': 50,
      'totalReferrals': 2,
      'membershipPaidReferrals': 2,
    },
    {
      'rank': 3,
      'memberId': 'member-a',
      'name': 'Ama Mensah',
      'points': 35,
      'totalReferrals': 2,
      'membershipPaidReferrals': 1,
    },
  ];

  (int, Object?) _referrals(RequestOptions r) => switch ((r.method, r.path)) {
    ('GET', 'referrals') => (
      200,
      ok({
        'referralCode': 'AMAMEN-7F3K2Q',
        'totalReferrals': _myReferrals.length,
        'pendingReferrals': _myReferrals.where((x) => x['status'] == 'Pending').length,
        'registeredReferrals': _myReferrals.where((x) => x['status'] != 'Pending').length,
        'membershipPaidReferrals': _myReferrals
            .where((x) => x['status'] == 'MembershipPaid')
            .length,
        'points': referralInfo.points,
        'rank': referralInfo.rank,
        'hasReferrerBadge': false,
      }),
    ),
    ('GET', 'referrals/list') => (200, ok(_myReferrals)),
    ('GET', 'referrals/leaderboard') => (200, ok(referrers)),
    ('POST', 'referrals/invite') => _invite('${(r.data as Map)['email']}'),
    _ => (404, {'code': 404, 'message': 'Not found: ${r.path}'}),
  };

  (int, Object?) _invite(String email) {
    if (_myReferrals.any((x) => x['referredEmail'] == email)) {
      return (400, {'code': 400, 'message': "You've already sent an invitation to this email."});
    }
    invitesSent.add(email);
    _myReferrals.insert(0, {
      'id': 'r${10 + invitesSent.length}',
      'referredEmail': email,
      'status': 'Pending',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    });
    const message = 'Thanks. If they are not a member yet, they will get an email with your link.';
    return (
      201,
      {
        'code': 201,
        'message': message,
        'data': {'message': message},
      },
    );
  }

  /// The badges the member has earned.
  List<Map<String, Object?>> badges = [];

  /// How far along the member is. Empty stands for a server that does not say.
  List<Map<String, Object?>> badgeProgress = [];

  /// Stories the member sent in, as the server received them.
  final storiesSent = <Map<String, Object?>>[];

  static final _published = <Map<String, Object?>>[
    {
      'id': 's1',
      'memberId': 'dir-130',
      'memberName': 'Esther Dogbe',
      'memberGraduationYear': 2016,
      'title': "Planning the pit that feeds Tarkwa's plant",
      'story':
          'Esther builds the quarterly pit designs at Gold Fields Ghana.\n\n'
          'She started as a graduate surveyor and moved into planning after teaching herself the scheduling software at night.',
      'imageUrl': 'https://images.unsplash.com/photo-1503387762-592deb58ef4e?auto=format&fit=crop&w=1200&q=70',
      'status': 'Approved',
      'featuredMonth': '2026-12-01T00:00:00Z',
      'isFeatured': true,
      'type': 'Manual',
      'createdAt': '2026-12-01T09:00:00Z',
    },
    {
      'id': 's2',
      'memberId': 'dir-11',
      'memberName': 'Kwabena Appiah',
      'title': 'Happy Birthday, Kwabena & Dzifa!',
      'story': 'Two birthdays today! Join us in wishing Kwabena Appiah and Dzifa Addo a very happy birthday.',
      'status': 'Approved',
      'type': 'Birthday',
      'coCelebrants': [
        {'memberId': 'dir-8', 'name': 'Dzifa Addo'},
      ],
      'createdAt': '2026-12-11T06:00:00Z',
    },
  ];

  final _mine = <Map<String, Object?>>[
    {
      'id': 's3',
      'memberId': 'member-a',
      'memberName': 'Ama Mensah',
      'title': 'My first site safety audit',
      'story': 'Three months into my graduate role I was asked to run the quarterly safety audit for the crusher area.',
      'status': 'Pending',
      'createdAt': '2026-12-10T09:00:00Z',
    },
    {
      'id': 's5',
      'memberId': 'member-a',
      'memberName': 'Ama Mensah',
      'title': 'Why I almost did not finish my degree',
      'story': 'In my second year I nearly dropped out to support my family. A lecturer found me a bursary.',
      'status': 'Rejected',
      'createdAt': '2026-11-13T09:00:00Z',
    },
  ];

  (int, Object?) _spotlights(RequestOptions r) {
    final parts = r.path.split('/');
    switch ((r.method, parts.skip(1).toList())) {
      case ('GET', []):
        return (200, ok(paged(_published)));
      case ('GET', ['mine']):
        return (200, ok(_mine));
      case ('GET', [final id]):
        // As the server: published stories, or the member's own. Anyone else's under review is not found.
        final item = [..._published, ..._mine].where((x) => x['id'] == id).firstOrNull;
        return item == null
            ? (404, {'code': 404, 'message': 'Spotlight not found'})
            : (200, ok(item));
      case ('POST', []):
        final body = (r.data as Map).cast<String, Object?>();
        if ('${body['story']}'.trim().length < 20) {
          return (
            400,
            {'code': 400, 'message': 'Tell a little more of your story: at least 20 characters.'},
          );
        }
        storiesSent.add(body);
        _mine.insert(0, {
          'id': 's${10 + storiesSent.length}',
          'memberId': 'member-a',
          'memberName': 'Ama Mensah',
          ...body,
          'status': 'Pending',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        });
        return (201, ok(_mine.first));
    }
    return (404, {'code': 404, 'message': 'Not found: ${r.path}'});
  }

  /// The page of every album photo list the app asked for.
  final albumPhotoPages = <int>[];

  static const _alumniDinner = [
    ('1511795409834-ef04bbd61622', 'The hall before guests arrived'),
    ('1529156069898-49953e39b3ac', 'Class of 2010 at table four'),
    ('1540575467063-178a50c2df87', "The Vice-Chancellor's welcome"),
    ('1475721027785-f74eccf877e2', 'Keynote: forty years of mining in Tarkwa'),
    ('1505373877841-8d25f7d46678', 'Awards for long service'),
    ('1517457373958-b7bdd4587205', 'Dancing after dinner'),
  ];

  static final albums = <Map<String, Object?>>[
    {
      'id': 'a1',
      'title': 'Homecoming 2026',
      'description': "Three days on campus: the founders' walk, the football match and the dinner.",
      'coverImageUrl': 'https://images.unsplash.com/photo-1511795409834-ef04bbd61622?auto=format&fit=crop&w=800&q=70',
      'photoCount': 45,
      'createdAt': '2026-11-02T09:00:00Z',
    },
    {
      'id': 'a2',
      'title': 'Women in Mining breakfast',
      'coverImageUrl': 'https://images.unsplash.com/photo-1543269865-cbf427effbad?auto=format&fit=crop&w=800&q=70',
      'photoCount': 1,
      'communityId': 'g1',
      'createdAt': '2026-10-20T09:00:00Z',
    },
    {
      'id': 'a3',
      'title': 'Site visit: Tarkwa mine',
      'photoCount': 0,
      'createdAt': '2026-09-12T09:00:00Z',
    },
  ];

  (int, Object?) _albums(RequestOptions r) {
    final parts = r.path.split('/');
    Map<String, Object?>? find(String id) => albums.where((x) => x['id'] == id).firstOrNull;
    switch ((r.method, parts.skip(1).toList())) {
      case ('GET', []):
        final search = (r.queryParameters['search'] as String? ?? '').toLowerCase();
        return (
          200,
          ok(
            paged(
              albums
                  .where((x) => search.isEmpty || '${x['title']}'.toLowerCase().contains(search))
                  .toList(),
            ),
          ),
        );
      case ('GET', [final id]):
        final item = find(id);
        return item == null ? (404, {'code': 404, 'message': 'Album not found'}) : (200, ok(item));
      case ('GET', [final id, 'photos']):
        final item = find(id);
        if (item == null) return (404, {'code': 404, 'message': 'Album not found'});
        final total = item['photoCount']! as int;
        final page = int.parse('${r.queryParameters['page'] ?? 1}');
        final size = int.parse('${r.queryParameters['pageSize'] ?? 10}');
        albumPhotoPages.add(page);
        final start = (page - 1) * size;
        return (
          200,
          ok({
            'pageIndex': page,
            'pageSize': size,
            'totalCount': total,
            'totalPages': (total / size).ceil(),
            'results': [
              for (var i = start; i < total && i < start + size; i++)
                {
                  'id': '$id-p$i',
                  'url':
                      'https://images.unsplash.com/photo-${_alumniDinner[i % _alumniDinner.length].$1}?auto=format&fit=crop&w=1600&q=70&n=$i',
                  'caption': i < _alumniDinner.length ? _alumniDinner[i].$2 : null,
                  'createdAt': '2026-11-02T09:00:00Z',
                },
            ],
          }),
        );
    }
    return (404, {'code': 404, 'message': 'Not found: ${r.path}'});
  }

  final jobQueries = <Map<String, dynamic>>[];
  final suggestions = <Map<String, Object?>>[];

  static final jobs = <Map<String, Object?>>[
    {
      'id': 'j1',
      'title': 'Graduate Mining Engineer',
      'company': 'Gold Fields Ghana',
      'location': 'Tarkwa',
      'type': 'Full-time',
      'description': '<p>Join the planning team on site.</p><ul><li>BSc Mining Engineering</li><li>Willing to work a 14/7 roster</li></ul>',
      'applyUrl': 'careers.example.com/apply',
      'bannerImageUrl': 'https://images.unsplash.com/photo-1541888946425-d81bb19240f5?auto=format&fit=crop&w=1200&q=70',
      'deadline': DateTime.now().add(const Duration(days: 3)).toUtc().toIso8601String(),
      'status': 'Active',
      'createdAt': DateTime.now().subtract(const Duration(days: 2)).toUtc().toIso8601String(),
    },
    {
      'id': 'j2',
      'title': 'Postgraduate Scholarship in Geology',
      'company': 'Minerals Commission',
      'location': 'Accra',
      'type': 'Scholarship',
      'communityName': 'Class of 2015',
      'deadline': DateTime.now().add(const Duration(days: 40)).toUtc().toIso8601String(),
      'status': 'Active',
      'createdAt': DateTime.now().subtract(const Duration(days: 5)).toUtc().toIso8601String(),
    },
  ];

  (int, Object?) _jobs(RequestOptions r) {
    final parts = r.path.split('/');
    switch ((r.method, parts.skip(1).toList())) {
      case ('GET', []):
        jobQueries.add(Map.of(r.queryParameters));
        final type = r.queryParameters['type'] as String?;
        final search = (r.queryParameters['search'] as String? ?? '').toLowerCase();
        return (
          200,
          ok(
            paged(
              jobs
                  .where((j) => type == null || j['type'] == type)
                  .where(
                    (j) =>
                        search.isEmpty ||
                        '${j['title']} ${j['company']} ${j['location']}'.toLowerCase().contains(
                          search,
                        ),
                  )
                  .toList(),
            ),
          ),
        );
      case ('POST', ['suggest']):
        final body = (r.data as Map).cast<String, Object?>();
        if (suggestions.length >= 3) {
          return (
            400,
            {
              'code': 400,
              'message':
                  'You already have 3 suggestions waiting for review. Please wait for those first.',
            },
          );
        }
        suggestions.add(body);
        return (201, ok(body));
      case ('GET', [final id]):
        final job = jobs.where((j) => j['id'] == id).firstOrNull;
        return job == null ? (404, {'code': 404, 'message': 'Job not found'}) : (200, ok(job));
    }
    return (404, {'code': 404, 'message': 'Not found: ${r.path}'});
  }

  static const _people = {'d1': 'Kwesi Boateng', 'd2': 'Efua Asante', 'd3': 'Yaw Darko'};

  static Map<String, Object?> _post(
    String id,
    String authorId,
    String name,
    String content, {
    int helpful = 0,
  }) => {
    'id': id,
    'authorId': authorId,
    'authorName': name,
    'content': content,
    'helpfulCount': helpful,
    'markedHelpfulByMe': false,
    'createdAt': DateTime.now().subtract(const Duration(hours: 4)).toUtc().toIso8601String(),
  };

  Object? _forum(RequestOptions r) {
    final parts = r.path.split('/');
    switch ((r.method, parts.skip(1).toList())) {
      case ('GET', ['categories']):
        return paged([
          {'id': 'cat1', 'name': 'Careers', 'sortOrder': 2},
          {'id': 'cat2', 'name': 'General', 'sortOrder': 1},
        ]);
      case ('GET', ['threads']):
        final q = r.queryParameters;
        threadQueries.add(q);
        final search = (q['search'] as String? ?? '').toLowerCase();
        return paged([
          for (final t in threads)
            if (!blocked.contains(t['authorId']) &&
                (q['categoryId'] == null || t['categoryId'] == q['categoryId']) &&
                t['communityId'] == q['communityId'] &&
                (search.isEmpty || (t['title']! as String).toLowerCase().contains(search)))
              t,
        ]);
      case ('POST', ['threads']):
        final body = (r.data as Map).cast<String, Object?>();
        final thread = {
          'id': 't-new',
          'title': body['title'],
          'categoryId': body['categoryId'],
          'communityId': body['communityId'],
          'authorId': 'member-a',
          'authorName': 'Ama Mensah',
          'replyCount': 0,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        };
        threads.insert(0, thread);
        posts['t-new'] = [_post('p-new', 'member-a', 'Ama Mensah', body['content']! as String)];
        return thread;
      case ('GET', ['threads', final id]):
        return threads.firstWhere(
          (t) => t['id'] == id && !blocked.contains(t['authorId']),
          orElse: () => throw const _NotFound(),
        );
      case ('GET', ['threads', final id, 'posts']):
        return paged([
          for (final p in posts[id] ?? const <Map<String, Object?>>[])
            if (!blocked.contains(p['authorId'])) p,
        ]);
      case ('POST', ['threads', final id, 'reply']):
        final reply = _post(
          'p${posts[id]!.length + 10}',
          'member-a',
          'Ama Mensah',
          (r.data as Map)['content'] as String,
        );
        posts[id]!.add(reply);
        final thread = threads.firstWhere((t) => t['id'] == id);
        thread['replyCount'] = (thread['replyCount']! as int) + 1;
        return reply;
      case ('POST', ['posts', final id, 'helpful']):
        final post = posts.values.expand((p) => p).firstWhere((p) => p['id'] == id);
        final marked = !(post['markedHelpfulByMe']! as bool);
        post['markedHelpfulByMe'] = marked;
        post['helpfulCount'] = (post['helpfulCount']! as int) + (marked ? 1 : -1);
        return {'marked': marked, 'helpfulCount': post['helpfulCount']};
    }
    throw const _NotFound();
  }

  static final DateTime _soon = DateTime.now().add(const Duration(days: 10));

  /// The shop's products. Stock and status can be changed by a test.
  final products = <Map<String, Object?>>[
    {
      'id': 'gown',
      'name': 'Graduation gown hire',
      'description': '<p>The full gown, hood and cap, cleaned and pressed.</p>',
      'price': 150,
      'imageUrls': ['https://images.test/gown.jpg'],
      'quantityAvailable': 6,
      'deliveryInfo': 'Collect from the Alumni Office.',
      'status': 'Active',
      'variantOptionTypes': ['Size'],
      'variants': [
        {
          'id': 'gown-m',
          'options': {'Size': 'M'},
          'price': 150,
          'quantityAvailable': 4,
        },
        {
          'id': 'gown-l',
          'options': {'Size': 'L'},
          'price': 150,
          'quantityAvailable': 0,
        },
        {
          'id': 'gown-xl',
          'options': {'Size': 'XL'},
          'price': 170,
          'quantityAvailable': 2,
        },
      ],
      'priceLabel': 'for the ceremony',
      'trackStock': true,
      'details': [
        {'label': 'Includes', 'value': 'Gown, hood and cap'},
      ],
      'fields': [
        {
          'key': 'faculty',
          'label': 'Faculty',
          'type': 'Select',
          'required': true,
          'options': ['Engineering', 'Geosciences'],
        },
      ],
      'deliveryFields': <Object?>[],
      'stages': ['Ordered', 'Ready for pickup', 'Collected'],
    },
    {
      'id': 'ball',
      'name': 'Old Students match ball',
      'description': '',
      'price': 180,
      'imageUrls': <Object?>[],
      'quantityAvailable': 3,
      'status': 'Active',
      'variantOptionTypes': <Object?>[],
      'variants': <Object?>[],
      'trackStock': true,
      'details': <Object?>[],
      'fields': <Object?>[],
      'deliveryFields': <Object?>[],
      'stages': <Object?>[],
    },
  ];

  /// The member's shop orders, newest first.
  final orders = <Map<String, Object?>>[
    {
      'id': 'o1',
      'orderNumber': 'B3R9W1LD',
      'totalAmount': 500,
      'status': 'Successful',
      'createdAt': DateTime(2026, 10, 20).toUtc().toIso8601String(),
      'confirmedAt': DateTime(2026, 10, 20).toUtc().toIso8601String(),
      'items': [
        {
          'productName': 'Library donor wall brick',
          'unitPrice': 500,
          'quantity': 1,
          'stages': ['Ordered', 'Engraved', 'On the wall'],
          'currentStage': 'Engraved',
          'answers': [
            {'section': 'Details', 'label': 'First line', 'type': 'Text', 'value': 'Ama Mensah'},
          ],
          'updates': [
            {
              'changedAt': DateTime(2026, 11, 2).toUtc().toIso8601String(),
              'stage': 'Engraved',
              'note': 'It goes up with the next batch.',
              'changedByStaffName': 'Akosua Frimpong',
            },
          ],
        },
      ],
      'deliveryStatusHistory': <Object?>[],
    },
  ];

  /// Checkouts started through the app, as the cart bodies the app sent.
  final checkouts = <Map<String, Object?>>[];

  (int, Object?) _store(RequestOptions r) {
    final parts = r.path.split('/').skip(1).toList();
    switch ((r.method, parts)) {
      case ('GET', ['products']):
        return (
          200,
          ok(
            paged([
              for (final p in products)
                if (p['status'] == 'Active') p,
            ]),
          ),
        );
      case ('GET', ['products', final id]):
        final p = products.where((p) => p['id'] == id && p['status'] == 'Active').firstOrNull;
        return p == null ? (404, {'message': 'Product not found'}) : (200, ok(p));
      case ('POST', ['checkout']):
        final body = r.data is FormData
            ? (jsonDecode((r.data as FormData).fields.single.value) as Map).cast<String, Object?>()
            : (r.data as Map).cast<String, Object?>();
        checkouts.add(body);
        return (200, ok({'reference': 'so-${checkouts.length}'}));
      case ('GET', ['orders', final ref, 'status']):
        return (200, ok({'reference': ref, 'status': paymentStatus}));
      case ('GET', ['orders']):
        return (200, ok(paged(orders)));
    }
    return (404, {'message': 'Not found'});
  }

  /// Services on offer. Status can be changed by a test.
  final serviceTypes = <Map<String, Object?>>[
    {
      'id': 'transcript',
      'name': 'Official academic transcript',
      'description':
          '<p>A full record of your courses and grades, <b>sealed</b> by the Registry.</p>',
      'price': 120,
      'status': 'Active',
      'stages': ['Received', 'Checking records', 'Printing and sealing', 'Ready or sent'],
      'fields': [
        {'key': 'index', 'label': 'Index number', 'type': 'Text', 'required': true},
        {
          'key': 'delivery',
          'label': 'How you want it',
          'type': 'Select',
          'required': true,
          'options': ['Collect at the Registry', 'Courier within Ghana'],
        },
        {'key': 'id-card', 'label': 'Ghana Card or passport', 'type': 'File', 'required': false},
      ],
    },
    {
      'id': 'letter',
      'name': 'Letter of introduction',
      'description': '',
      'price': 50,
      'status': 'Active',
      'stages': ['Received'],
      'fields': <Object?>[],
    },
  ];

  /// The member's service requests, newest first.
  final serviceRequests = <Map<String, Object?>>[
    {
      'id': 'r1',
      'requestNumber': 'T4X8K2PA',
      'serviceTypeId': 'transcript',
      'serviceTypeName': 'Official academic transcript',
      'amount': 120,
      'fieldAnswers': {'index': '9420718', 'delivery': 'Courier within Ghana'},
      'attachments': {'id-card': 'https://files.test/ghana-card.jpg'},
      'paymentStatus': 'Successful',
      'transactionRef': 'sr-ref-1',
      'confirmedAt': '2026-12-08T10:00:00Z',
      'currentStage': 'Checking records',
      'createdAt': '2026-12-08T09:55:00Z',
      'updates': [
        {
          'changedAt': '2026-12-10T11:00:00Z',
          'stage': 'Checking records',
          'note': 'Your records for 2020 are confirmed.',
          'changedByStaffName': 'Kwame Asante',
        },
      ],
    },
    {
      'id': 'r2',
      'requestNumber': 'L2Q6V8RS',
      'serviceTypeId': 'letter',
      'serviceTypeName': 'Letter of introduction',
      'amount': 50,
      'paymentStatus': 'Pending',
      'transactionRef': 'sr-ref-2',
      'currentStage': 'Received',
      'createdAt': '2026-12-12T09:00:00Z',
    },
  ];

  /// What each service request sent: its form fields, and the names of its file parts.
  final serviceForms = <Map<String, Object?>>[];

  (int, Object?) _services(RequestOptions r) {
    final parts = r.path.split('/').skip(1).toList();
    switch ((r.method, parts)) {
      case ('GET', ['types']):
        return (
          200,
          ok(
            paged([
              for (final t in serviceTypes)
                if (t['status'] == 'Active') t,
            ]),
          ),
        );
      case ('GET', ['types', final id]):
        final t = serviceTypes.where((t) => t['id'] == id && t['status'] == 'Active').firstOrNull;
        return t == null ? (404, {'message': 'Service not found'}) : (200, ok(t));
      case ('POST', ['requests']):
        final form = r.data as FormData;
        serviceForms.add({
          for (final f in form.fields) f.key: f.value,
          'files': [for (final f in form.files) f.key],
        });
        return (200, ok({'reference': 'sr-${serviceForms.length}', 'requestId': 'new'}));
      case ('GET', ['requests', final ref, 'status']):
        return (200, ok({'reference': ref, 'paymentStatus': paymentStatus, 'message': ''}));
      case ('GET', ['requests']):
        return (200, ok(paged(serviceRequests)));
    }
    return (404, {'message': 'Not found'});
  }

  /// Live businesses other members see, and the member's own listing (null when they have none).
  final businesses = <Map<String, Object?>>[
    {
      'id': 'b1',
      'businessName': 'Nyarko Steel & Fabrication',
      'description':
          'Structural steel, conveyor guards and ore chutes for mines in the Western Region.',
      'location': 'Kansaworado Industrial Area, Takoradi',
      'logoUrl': 'https://images.unsplash.com/photo-1504917595217-d4dc5ebe6122?w=400&h=400',
      'bannerUrl': 'https://images.unsplash.com/photo-1504917595217-d4dc5ebe6122?w=1200',
      'phoneNumber': '+233 24 412 7781',
      'email': 'works@nyarkosteel.example.com',
      'websiteUrl': 'https://www.nyarkosteel.example.com/',
      'memberName': 'Kwame Nyarko',
      'status': 'Approved',
    },
    {
      'id': 'b2',
      'businessName': 'OreSight Analytics',
      'description': 'Dashboards from your fleet, plant and grade-control data.',
      'location': 'East Legon, Accra',
      'email': 'hello@oresight.example.com',
      'memberName': 'Daniel Tagoe',
      'status': 'Approved',
    },
  ];
  Map<String, Object?>? myBusiness;
  final businessForms = <(String, Map<String, Object?>)>[];

  (int, Object?) _businesses(RequestOptions r) {
    final parts = r.path.split('/').skip(1).toList();
    Map<String, Object?> fields() {
      final form = r.data as FormData;
      return {
        for (final f in form.fields) f.key: f.value,
        'files': [for (final f in form.files) f.key],
      };
    }

    switch ((r.method, parts)) {
      case ('GET', []):
        final q = (r.queryParameters['search'] as String? ?? '').toLowerCase();
        return (
          200,
          ok(
            paged([
              for (final b in businesses)
                if ((b['businessName']! as String).toLowerCase().contains(q)) b,
            ]),
          ),
        );
      case ('GET', ['mine']):
        return (200, ok([?myBusiness]));
      case ('GET', [final id]):
        final b = businesses.where((b) => b['id'] == id).firstOrNull;
        return b == null ? (404, {'message': 'Business listing not found'}) : (200, ok(b));
      case ('POST', []):
        final f = fields();
        businessForms.add(('POST', f));
        myBusiness = {...f, 'id': 'mine', 'status': 'Pending'}..remove('files');
        return (201, ok(myBusiness));
      case ('PUT', [final id, 'hide' || 'unhide']):
        myBusiness = {...?myBusiness, 'isHiddenByMember': parts.last == 'hide'};
        return (200, ok(myBusiness?..['id'] = id));
      case ('PUT', [final id]):
        final f = fields();
        businessForms.add(('PUT $id', f));
        return (200, ok(myBusiness));
      case ('DELETE', [_]):
        myBusiness = null;
        return (200, ok(null));
    }
    return (404, {'message': 'Not found'});
  }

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

  /// Who has put themselves on the alumni map.
  List<Map<String, Object?>> mapMembers = [
    {
      'id': 'm2',
      'firstName': 'Kofi',
      'lastName': 'Boateng',
      'location': 'Kumasi, Ghana',
      'latitude': 6.7,
      'longitude': -1.6,
      'graduationYear': 2018,
    },
    {
      'id': 'm3',
      'firstName': 'Esi',
      'lastName': 'Sarpong',
      'location': 'Kumasi, Ghana',
      'latitude': 6.7,
      'longitude': -1.6,
      'graduationYear': 2015,
    },
    {
      'id': 'm4',
      'firstName': 'Afia',
      'lastName': 'Owusu',
      'location': 'London, UK',
      'latitude': 51.5,
      'longitude': -0.1,
      'graduationYear': 2012,
    },
  ];

  /// What the fundraiser `f1` has on top of the standard one, and who has given to it and pledged.
  Map<String, Object?> fundraiserExtras = {};
  List<String> supporters = [];
  List<Map<String, Object?>> pledges = [];

  Object? _cancelPledge(String id) {
    pledges.removeWhere((x) => x['id'] == id);
    return null;
  }

  Object? _pledge(Map<dynamic, dynamic> body) {
    pledges.add({
      'id': 'pl${pledges.length + 1}',
      ...body.cast<String, Object?>(),
      'paid': 0,
      'outstanding': body['amount'],
      'state': 'Pledged',
    });
    return pledges.last;
  }

  /// The groups the member may act for as a leader, and what they have sent as one.
  List<Map<String, Object?>> ledGroups = [];
  int messagesLeftToday = 3;
  final leaderSent = <(String, Map<String, Object?>)>[];

  Object? _leaderSent(String path, Object? body) {
    leaderSent.add((
      path,
      body is FormData ? {for (final f in body.fields) f.key: f.value} : (body! as Map).cast(),
    ));
    return null;
  }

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
    'description':
        '<p>Bring the family. Jollof, kelewele and games for the children from noon.</p>',
    'bannerImageUrl': 'https://images.unsplash.com/photo-1529156069898-49953e39b3ac?auto=format&fit=crop&w=1200&q=70',
    'imageUrls': [
      // The banner again, as the web saves it: the app shows it once.
      'https://images.unsplash.com/photo-1529156069898-49953e39b3ac?auto=format&fit=crop&w=1200&q=70',
      'https://images.unsplash.com/photo-1574629810360-7efbbe195018?auto=format&fit=crop&w=1200&q=70',
      'https://images.unsplash.com/photo-1540575467063-178a50c2df87?auto=format&fit=crop&w=1200&q=70',
    ],
    'youtubeVideoUrls': ['https://youtu.be/eIho2S0ZahI'],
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
    'description':
        '<p>New microscopes for the lab, plus glassware and safety gear for 200 students.</p>',
    'bannerImageUrl': 'https://images.unsplash.com/photo-1532094349884-543bc11b234d?auto=format&fit=crop&w=1200&q=70',
  };

  (int, Object?) _forumResponse(RequestOptions r) {
    try {
      return (200, ok(_forum(r)));
    } on _NotFound {
      return (404, {'code': 404, 'message': 'Thread not found'});
    }
  }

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
      ('GET', 'public/institution/theme') => (
        200,
        ok({'disabledFeatures': disabledFeatures, 'graduationYearMode': ?graduationYearMode}),
      ),
      ('GET', 'auth/me') => (200, ok(me)),
      ('POST', 'devicetokens') => (200, ok(null)),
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
      ('GET', 'contributions/summary') => (
        200,
        ok({
          'totalPaid': 450,
          'totalPaidThisYear': 0,
          'paidCampaignIds': [...paidCampaigns, if (duesPaid) 'c1'],
        }),
      ),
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
            {
              'kind': 'Spotlight',
              'entityId': 's1',
              'personName': 'Esther Dogbe',
              'title': "Planning the pit that feeds Tarkwa's plant",
              'occurredAt': DateTime.now().toUtc().toIso8601String(),
            },
          ],
        }),
      ),
      ('GET', 'events') => (
        200,
        ok(
          paged(
            r.queryParameters['status'] == 'Completed' ||
                    !{null, 'g1'}.contains(r.queryParameters['communityId'])
                ? []
                : [event],
          ),
        ),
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
      ('GET', 'news') when r.queryParameters.containsKey('communityId') => (
        200,
        ok(
          paged([
            if (r.queryParameters['communityId'] == 'g1')
              {
                'id': 'gn1',
                'title': 'Chapter meets at Adum on Friday',
                'content': '<p>We have the upstairs room from 6pm.</p>',
                'category': 'News',
                'createdAt': DateTime.now().toUtc().toIso8601String(),
              },
          ]),
        ),
      ),
      ('GET', 'news') => (
        200,
        ok(
          paged([
            {
              'id': 'n1',
              'title': 'New library wing opens',
              'content': '<p>The wing opens on Monday, with 120 new desks and a quiet floor open all night during exams.</p>',
              'imageUrls': [
                'https://images.unsplash.com/photo-1481627834876-b7833e8f5570?auto=format&fit=crop&w=1200&q=70',
              ],
              'category': 'Campus',
              'createdAt': DateTime.now().toUtc().toIso8601String(),
            },
          ]),
        ),
      ),
      ('GET', 'news/n1') => (
        200,
        ok({
          'id': 'n1',
          'title': 'New library wing opens',
          'content': '<p>The wing opens on Monday, with 120 new desks and a quiet floor open all night during exams.</p>',
          'imageUrls': [
            for (final id in [
              '1481627834876-b7833e8f5570',
              '1562774053-701939374585',
              '1524178232363-1fb2b075b655',
              '1522202176988-66273c2fd55f',
              '1543269865-cbf427effbad',
              '1517457373958-b7bdd4587205',
            ])
              'https://images.unsplash.com/photo-$id?auto=format&fit=crop&w=1200&q=70',
          ],
          'youtubeVideoUrls': [
            'https://www.youtube.com/watch?v=HAnw168huqA',
            'https://vimeo.com/76979871',
          ],
          'category': 'Campus',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        }),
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
                'profilePictureUrl': 'https://images.unsplash.com/photo-1615813967515-e1838c1c5116?auto=format&fit=crop&w=400&q=70',
              },
          ]),
        ),
      ),
      ('GET', 'directory/suggestions') => (200, ok(<Object?>[])),
      ('GET', 'campaigns') => (
        200,
        ok(
          paged([
            {...dues, ...duesExtras},
            fundraiser,
          ]),
        ),
      ),
      ('GET', 'campaigns/c1') => (200, ok({...dues, ...duesExtras})),
      ('GET', 'contributions/membership/options/c1') => (
        200,
        ok({
          'campaignId': 'c1',
          'year': 2026,
          'isPaidUp': duesPaid,
          'isPaidInFull': duesPaid,
          'unpaidMonths': duesPaid ? <int>[] : [for (var m = 1; m <= 12; m++) m],
          'monthsDueNow': duesPaid ? 0 : 3,
          'yearAmount': duesPaid ? null : 150,
          ...duesOptions,
        }),
      ),
      ('GET', 'campaigns/f1') => (200, ok({...fundraiser, ...fundraiserExtras})),
      ('GET', 'campaigns/f1/wall-of-support') => (
        200,
        ok([
          for (final name in supporters) {'name': name},
        ]),
      ),
      ('GET', 'pledges') => (200, ok(pledges)),
      ('POST', 'pledges') => (200, ok(_pledge(r.data as Map))),
      ('DELETE', final p) when p.startsWith('pledges/') => (
        200,
        ok(_cancelPledge(p.split('/').last)),
      ),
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
      ('GET', 'badges') => (200, ok(badges)),
      ('GET', 'badges/progress') => (200, ok(badgeProgress)),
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
          'authorizationUrl': checkoutUrl,
          'unused': payments.add({'path': path, ...(r.data as Map).cast()}),
        }),
      ),
      ('GET', final p) when p.startsWith('contributions/paystack/status/') => (
        200,
        ok({'reference': p.split('/').last, 'status': paymentStatus}),
      ),
      ('GET', 'blocks') => (
        200,
        ok([
          for (final id in blocked) {'id': id, 'name': _people[id] ?? id, 'graduationYear': 2018},
        ]),
      ),
      ('POST', 'blocks') => (200, ok(blocked.add((r.data as Map)['memberId'] as String))),
      ('DELETE', final p) when p.startsWith('blocks/') => (
        200,
        ok(blocked.remove(p.split('/')[1])),
      ),
      ('POST', 'reports') => (200, ok({'count': (reports..add((r.data as Map).cast())).length})),
      (_, final p) when p.startsWith('forum/') => _forumResponse(r),
      (_, final p) when p.startsWith('store/') => _store(r),
      (_, final p) when p.startsWith('services/') => _services(r),
      (_, final p) when p == 'business-directory' || p.startsWith('business-directory/') =>
        _businesses(r),
      (_, final p) when p == 'jobs' || p.startsWith('jobs/') => _jobs(r),
      ('GET', 'manage/groups') => (200, ok(ledGroups)),
      ('GET', final p) when p.startsWith('manage/groups/') && p.endsWith('/channels') => (
        200,
        ok({'recipients': 13, 'leftToday': messagesLeftToday}),
      ),
      ('POST', final p) when p.startsWith('manage/groups/') => (200, ok(_leaderSent(p, r.data))),
      (_, final p) when p == 'communities' || p.startsWith('communities/') => _groups(r),
      (_, final p) when p == 'introductions' || p.startsWith('introductions/') => _introductions(r),
      (_, final p) when p.startsWith('mentorship/') => _mentorship(r),
      (_, final p) when p == 'polls' || p.startsWith('polls/') => _polls(r),
      (_, final p) when p == 'resources' || p.startsWith('resources/') => _resources(r),
      (_, final p) when p == 'albums' || p.startsWith('albums/') => _albums(r),
      (_, final p) when p == 'spotlights' || p.startsWith('spotlights/') => _spotlights(r),
      ('GET', 'directory/map') => (200, ok(mapMembers)),
      ('GET', 'leaderboard') => (200, ok(leaderboard)),
      (_, final p) when p == 'referrals' || p.startsWith('referrals/') => _referrals(r),
      _ => (404, {'code': 404, 'message': 'Not found: $path'}),
    };
  }
}

/// A forum request for something the fake server doesn't have.
class _NotFound implements Exception {
  const _NotFound();
}

/// The member's referral points and place, which tests can change.
class ReferralFixture {
  const ReferralFixture({this.points = 0, this.rank});

  final int points;
  final int? rank;
}

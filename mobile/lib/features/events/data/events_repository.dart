import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/events/domain/event_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'events_repository.g.dart';

enum EventListKind { upcoming, past }

/// Someone with a seat at an event.
class EventAttendee {
  const EventAttendee({required this.id, required this.name, this.photoUrl, this.graduationYear});

  factory EventAttendee.fromJson(Map<String, dynamic> json) => EventAttendee(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    photoUrl: json['photoUrl'] as String?,
    graduationYear: json['graduationYear'] as int?,
  );

  final String id;
  final String name;
  final String? photoUrl;
  final int? graduationYear;
}

/// Who is going to an event. [total] counts every seat; [people] are the ones this member may see,
/// without the member themselves.
class EventAttendees {
  const EventAttendees({required this.total, required this.people});

  factory EventAttendees.fromJson(Map<String, dynamic> json) => EventAttendees(
    total: json['total'] as int? ?? 0,
    people: [
      for (final e in json['people'] as List<dynamic>? ?? const [])
        EventAttendee.fromJson(e as Map<String, dynamic>),
    ],
  );

  final int total;
  final List<EventAttendee> people;
}

class EventsRepository {
  const EventsRepository(this._api);

  final MemberApi _api;

  Future<Paged<AlumniEvent>> list(
    EventListKind kind, {
    int page = 1,
    int pageSize = 20,
    String? communityId,
  }) => _api.get(
    'events',
    (d) => Paged.fromJson(d, AlumniEvent.fromJson),
    query: {
      'page': page,
      'pageSize': pageSize,
      // "Upcoming" includes events happening now; finished ones are "Completed".
      'status': kind == EventListKind.upcoming ? 'Upcoming' : 'Completed',
      // Upcoming soonest first; past most recent first.
      'sortDir': kind == EventListKind.upcoming ? 'asc' : 'desc',
      'communityId': communityId,
    },
  );

  /// Every event the member can see, past, coming and cancelled, soonest first: for the calendar.
  Future<List<AlumniEvent>> everything({int pageSize = 200}) => _api.get(
    'events',
    (d) => Paged.fromJson(d, AlumniEvent.fromJson).items,
    query: {'page': 1, 'pageSize': pageSize, 'status': 'All', 'sortDir': 'asc'},
  );

  Future<AlumniEvent> byId(String id) =>
      _api.get('events/$id', (d) => AlumniEvent.fromJson(d! as Map<String, dynamic>));

  Future<EventAttendees> attendees(String eventId) => _api.get(
    'events/$eventId/attendees',
    (d) => EventAttendees.fromJson(d! as Map<String, dynamic>),
  );

  Future<List<EventRsvp>> myRsvps() => _api.get(
    'events/my-rsvps',
    (d) => listOf(d, EventRsvp.fromJson),
    query: {'status': 'Confirmed'},
  );

  Future<void> rsvp(String eventId) => _api.post('events/rsvp', (_) {}, body: {'eventId': eventId});

  Future<void> cancelRsvp(String eventId) => _api.delete('events/$eventId/rsvp');
}

@Riverpod(keepAlive: true)
EventsRepository eventsRepository(Ref ref) => EventsRepository(ref.watch(memberApiProvider));

/// Faces are a bonus on top of an event: if they can't load, the count stands on its own.
@Riverpod(retry: _noRetry)
Future<EventAttendees> eventAttendees(Ref ref, String eventId) =>
    ref.watch(eventsRepositoryProvider).attendees(eventId);

Duration? _noRetry(int retryCount, Object error) => null;

import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/events/domain/event_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'events_repository.g.dart';

enum EventListKind { upcoming, past }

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

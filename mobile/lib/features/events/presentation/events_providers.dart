import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/features/events/data/events_repository.dart';
import 'package:alumunion_app/features/events/domain/event_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'events_providers.g.dart';

@riverpod
class EventList extends _$EventList {
  @override
  Future<PagedList<AlumniEvent>> build(EventListKind kind) async =>
      PagedList.first(await ref.watch(eventsRepositoryProvider).list(kind));

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(eventsRepositoryProvider).list(kind, page: page),
  );
}

@riverpod
Future<AlumniEvent> eventDetail(Ref ref, String id) => ref.watch(eventsRepositoryProvider).byId(id);

/// The member's RSVPs, by event. Changes show at once and are undone if the server refuses.
@Riverpod(keepAlive: true)
class MyRsvps extends _$MyRsvps {
  @override
  Future<Map<String, EventRsvp>> build() async {
    final rsvps = await ref.watch(eventsRepositoryProvider).myRsvps();
    return {for (final r in rsvps) r.eventId: r};
  }

  Future<void> rsvp(AlumniEvent event) async {
    final before = state.value ?? const {};
    state = AsyncData({
      ...before,
      event.id: EventRsvp(id: 'pending', eventId: event.id, eventTitle: event.title),
    });
    try {
      await ref.read(eventsRepositoryProvider).rsvp(event.id);
    } on Object {
      state = AsyncData(before);
      rethrow;
    }
    _refreshCounts(event.id);
  }

  Future<void> cancel(String eventId) async {
    final before = state.value ?? const {};
    state = AsyncData({...before}..remove(eventId));
    try {
      await ref.read(eventsRepositoryProvider).cancelRsvp(eventId);
    } on Object {
      state = AsyncData(before);
      rethrow;
    }
    _refreshCounts(eventId);
  }

  /// The "N going" figures changed: reload them quietly, keeping what is on screen meanwhile.
  void _refreshCounts(String eventId) {
    ref
      ..invalidate(eventDetailProvider(eventId))
      ..invalidate(eventListProvider(EventListKind.upcoming))
      ..invalidateSelf();
  }
}

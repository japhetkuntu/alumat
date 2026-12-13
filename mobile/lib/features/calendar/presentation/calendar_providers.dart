import 'package:alumunion_app/core/community/community_settings.dart';
import 'package:alumunion_app/core/format/format.dart';
import 'package:alumunion_app/features/calendar/domain/calendar_models.dart';
import 'package:alumunion_app/features/events/data/events_repository.dart';
import 'package:alumunion_app/features/events/domain/event_models.dart';
import 'package:alumunion_app/features/events/presentation/events_providers.dart';
import 'package:alumunion_app/features/give/data/give_repository.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'calendar_providers.g.dart';

/// Events and payment deadlines together, by date. Each source shows only when the community has it switched on.
@riverpod
Future<List<CalendarEntry>> calendarEntries(Ref ref) async {
  final settings = await ref.watch(communitySettingsProvider.future);
  final eventsOn = settings.has(Feature.events);
  final paymentsOn = settings.has(Feature.contributions);

  final (events, going, campaigns, paid, pensioner) = await (
    eventsOn
        ? ref.watch(eventsRepositoryProvider).everything()
        : Future.syncValue(const <AlumniEvent>[]),
    eventsOn ? ref.watch(myRsvpsProvider.future) : Future.syncValue(const <String, EventRsvp>{}),
    paymentsOn
        ? ref.watch(giveRepositoryProvider).campaigns()
        : Future.syncValue(const <Campaign>[]),
    paymentsOn
        ? ref.watch(contributionSummaryProvider.future).then((s) => s.paidCampaignIds.toSet())
        : Future.syncValue(const <String>{}),
    ref.watch(myProfileProvider.future).then((p) => p.isPensioner),
  ).wait;

  return [
    for (final e in events.where((e) => !e.isCancelled))
      CalendarEntry(
        kind: CalendarKind.event,
        id: e.id,
        title: e.title,
        when: e.startDate.toLocal(),
        detail: [
          Format.time(e.startDate),
          if (e.venue.trim().isNotEmpty) e.venue.trim(),
        ].join(' · '),
        mine: going.containsKey(e.id),
        done: going.containsKey(e.id),
      ),
    for (final c in campaigns)
      if (c.isMembershipCampaign)
        CalendarEntry(
          kind: CalendarKind.dues,
          id: c.id,
          title: c.title,
          when: c.deadline.toLocal(),
          detail: 'Dues deadline · ${Format.money(c.amountFor(pensioner: pensioner))}',
          mine: true,
          done: paid.contains(c.id),
        )
      else
        CalendarEntry(
          kind: CalendarKind.fundraiser,
          id: c.id,
          title: c.title,
          when: c.deadline.toLocal(),
          detail: c.amountPerMember > 0
              ? 'Fundraiser closes · ${Format.money(c.amountFor(pensioner: pensioner))} suggested'
              : 'Fundraiser closes',
          mine: false,
          done: paid.contains(c.id),
        ),
  ]..sort((a, b) => a.when.compareTo(b.when));
}

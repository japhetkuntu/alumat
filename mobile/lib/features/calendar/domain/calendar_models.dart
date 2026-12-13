import 'package:alumunion_app/app/routes.dart';

enum CalendarKind { event, dues, fundraiser }

/// One dated thing on the member's calendar: an event, or the deadline of dues or a fundraiser.
class CalendarEntry {
  const CalendarEntry({
    required this.kind,
    required this.id,
    required this.title,
    required this.when,
    required this.detail,
    required this.mine,
    required this.done,
  });

  final CalendarKind kind;
  final String id;
  final String title;

  /// Local time: the day it falls on is the member's day, not the server's.
  final DateTime when;

  /// The line under the title: time and place, or what is asked.
  final String detail;

  /// On "Mine": events they are going to, and their dues.
  final bool mine;

  /// Nothing left to do: they are going, or they have paid or given.
  final bool done;

  String get route => kind == CalendarKind.event ? Routes.event(id) : Routes.campaign(id);

  DateTime get day => DateTime(when.year, when.month, when.day);
}

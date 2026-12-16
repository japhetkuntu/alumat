import 'package:alumunion_app/features/events/data/events_repository.dart';
import 'package:alumunion_app/features/events/presentation/event_going.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  EventAttendees going(int total, List<String> names) => EventAttendees(
    total: total,
    people: [for (final n in names) EventAttendee(id: n, name: n)],
  );

  String say(int total, List<String> names, {bool me = false, bool past = false}) =>
      goingSentence(going(total, names), me: me, past: past);

  test('names two people and counts the rest', () {
    expect(
      say(25, ['Kwesi Boateng', 'Esther Dogbe', 'Kofi A']),
      'Kwesi, Esther and 23 others are going',
    );
    expect(say(3, ['Kwesi B', 'Esther D', 'Kofi A']), 'Kwesi, Esther and 1 other are going');
  });

  test('reads naturally with one or two people', () {
    expect(say(1, ['Kwesi B']), 'Kwesi is going');
    expect(say(2, ['Kwesi B', 'Esther D']), 'Kwesi and Esther are going');
  });

  test('puts the member first when they are going', () {
    expect(
      say(4, ['Kwesi B', 'Esther D', 'Kofi A'], me: true),
      'You, Kwesi, Esther and 1 other are going',
    );
  });

  test('speaks of a past event in the past', () {
    expect(say(12, ['Kwesi B', 'Esther D'], past: true), 'Kwesi, Esther and 10 others were there');
  });
}

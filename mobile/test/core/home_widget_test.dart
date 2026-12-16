import 'dart:convert';

import 'package:alumunion_app/core/home_widget/home_widget.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/features/events/domain/event_models.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const session = Session(
    institution: InstitutionSummary(id: 'i', slug: 's', name: 'UMaT', primaryColorHex: '#0F766E'),
    member: SessionMember(id: 'me', email: 'a@b.test', firstName: 'Ama', lastName: 'Mensah'),
    tokens: AuthTokens(accessToken: 'secret-access', refreshToken: 'secret-refresh'),
  );
  const profile = MemberProfile(
    id: 'me',
    firstName: 'Ama',
    lastName: 'Mensah',
    memberNumber: 'M-42',
  );
  final events = [
    AlumniEvent(id: '1', title: 'Old', startDate: DateTime(2020), status: 'Completed'),
    AlumniEvent(id: '2', title: 'Homecoming', startDate: DateTime(2030)),
  ];

  Map<String, dynamic> read(String json) => jsonDecode(json) as Map<String, dynamic>;

  test('shows the member and their next event', () {
    expect(
      read(
        widgetContent(
          session: session,
          locked: false,
          profile: profile,
          membershipActive: true,
          events: events,
        ),
      ),
      {
        'community': 'UMaT',
        'color': '#0F766E',
        'name': 'Ama Mensah',
        'number': 'M-42',
        'status': 'Active member',
        'event': {'title': 'Homecoming', 'at': DateTime(2030).millisecondsSinceEpoch},
      },
    );
  });

  test('with the app lock on, nothing about the member is shown', () {
    final content = read(
      widgetContent(session: session, locked: true, profile: profile, membershipActive: true),
    );
    expect(content.keys, unorderedEquals(['community', 'color']));
  });

  test("another community's member is never shown under this one", () {
    final content = read(
      widgetContent(
        session: session,
        locked: false,
        profile: profile.copyWith(id: 'someone-else'),
        membershipActive: true,
      ),
    );
    expect(content.keys, unorderedEquals(['community', 'color']));
  });

  test('the sign-in is never part of what is saved', () {
    final json = widgetContent(session: session, locked: false, profile: profile, events: events);
    expect(json, isNot(contains('secret')));
    expect(json, isNot(contains('a@b.test')));
  });
}

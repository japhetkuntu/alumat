import 'dart:convert';

import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'leader_repository.g.dart';

/// What the signed-in member may do as a leader of one group. The server decides, and checks
/// again on every action.
class LedGroup {
  const LedGroup({required this.scopeType, required this.id, required this.privileges});

  factory LedGroup.fromJson(Map<String, dynamic> json) => LedGroup(
    scopeType: json['scopeType'] as String? ?? '',
    id: json['scopeId'] as String? ?? '',
    privileges: {...(json['privileges'] as List<dynamic>? ?? const []).cast<String>()},
  );

  final String scopeType;
  final String id;
  final Set<String> privileges;

  bool get canMessage => privileges.contains('MessageGroup');
  bool get canCreateEvents => privileges.contains('ManageEvents');
  bool get canPostNews => privileges.contains('PostNews');
}

/// How a message to the group can go out today.
class MessageAllowance {
  const MessageAllowance({required this.recipients, required this.leftToday});

  factory MessageAllowance.fromJson(Map<String, dynamic> json) => MessageAllowance(
    recipients: json['recipients'] as int? ?? 0,
    leftToday: json['leftToday'] as int? ?? 0,
  );

  final int recipients;
  final int leftToday;
}

class LeaderRepository {
  const LeaderRepository(this._api);

  final MemberApi _api;

  Future<List<LedGroup>> groups() => _api.get(
    'manage/groups',
    (d) => [for (final e in d as List<dynamic>? ?? const []) LedGroup.fromJson(asMap(e))],
  );

  Future<MessageAllowance> allowance(LedGroup g) => _api.get(
    'manage/groups/${g.scopeType}/${g.id}/channels',
    (d) => MessageAllowance.fromJson(asMap(d)),
  );

  Future<void> message(LedGroup g, String text) =>
      _api.post('manage/groups/${g.scopeType}/${g.id}/message', (_) {}, body: {'text': text});

  Future<void> postNews(LedGroup g, {required String title, required String text}) => _api.post(
    'manage/groups/${g.scopeType}/${g.id}/news',
    (_) {},
    body: FormData.fromMap({'Title': title, 'Content': paragraphs(text)}),
  );

  Future<void> createEvent(
    LedGroup g, {
    required String title,
    required String venue,
    required DateTime start,
    String description = '',
  }) => _api.post(
    'manage/groups/${g.scopeType}/${g.id}/events',
    (_) {},
    body: FormData.fromMap({
      'Title': title,
      'Venue': venue,
      'StartDate': start.toUtc().toIso8601String(),
      if (description.isNotEmpty) 'Description': paragraphs(description),
    }),
  );

  /// The leader's own code, which credits them for whoever joins the group through it.
  Future<String> inviteCode(String communityId) =>
      _api.get('communities/$communityId/invite', (d) => asMap(d)['referralCode'] as String);

  /// What was typed, as the HTML the server stores: one paragraph per block of text.
  static String paragraphs(String text) {
    const escape = HtmlEscape(HtmlEscapeMode.element);
    return [
      for (final p in text.trim().split(RegExp(r'\n\s*\n')))
        if (p.trim().isNotEmpty) '<p>${escape.convert(p.trim()).replaceAll('\n', '<br>')}</p>',
    ].join();
  }
}

@Riverpod(keepAlive: true)
LeaderRepository leaderRepository(Ref ref) => LeaderRepository(ref.watch(memberApiProvider));

/// The group with this id as its leader sees it, or null when the member doesn't lead it.
@riverpod
Future<LedGroup?> ledCommunity(Ref ref, String communityId) async {
  final groups = await ref.watch(leaderRepositoryProvider).groups();
  return groups
      .where((g) => g.id == communityId && g.scopeType.toLowerCase() == 'community')
      .firstOrNull;
}

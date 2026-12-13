import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/introductions/domain/introduction_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'introductions_repository.g.dart';

typedef IntroPage = ({List<IntroItem> items, String? nextCursor});

class IntroductionsRepository {
  const IntroductionsRepository(this._api);

  final MemberApi _api;

  Future<IntroState> stateWith(String memberId) =>
      _api.get('introductions/with/$memberId', (d) => IntroState.fromJson(asMap(d)));

  /// Asks [memberId] for an introduction. Nothing is shared until they accept.
  Future<IntroState> ask(String memberId, String reason) => _api.post(
    'introductions',
    (d) => IntroState.fromJson(asMap(d)),
    body: {'memberId': memberId, 'reason': reason.trim()},
  );

  Future<IntroPage> list(IntroBox box, {String? cursor, String? search, int limit = 25}) =>
      _api.get(
        'introductions',
        (d) {
          final json = asMap(d);
          return (
            items: listOf(json['items'], IntroItem.fromJson),
            nextCursor: json['nextCursor'] as String?,
          );
        },
        query: {
          'box': box.name,
          'cursor': cursor,
          'limit': limit,
          if ((search ?? '').trim().isNotEmpty) 'q': search!.trim(),
        },
      );

  Future<IntroSummary> summary() =>
      _api.get('introductions/summary', (d) => IntroSummary.fromJson(asMap(d)));

  /// The conversation. With [after], only newer messages (for polling); with [before], older ones.
  /// Opening it marks it read.
  Future<IntroDetail> open(String id, {DateTime? after, DateTime? before, int? limit}) => _api.get(
    'introductions/$id',
    (d) => IntroDetail.fromJson(asMap(d)),
    query: {
      'after': after?.toUtc().toIso8601String(),
      'before': before?.toUtc().toIso8601String(),
      'limit': limit,
    },
  );

  /// Accepts or declines a request. Accepting returns the conversation it opened (or reopened).
  Future<String?> answer(String id, {required bool accept}) => _api.post(
    'introductions/$id/${accept ? 'accept' : 'decline'}',
    (d) => d is Map ? d['introductionId'] as String? : null,
  );

  Future<void> withdraw(String id) => _api.post('introductions/$id/withdraw', (_) {});

  Future<void> end(String id) => _api.post('introductions/$id/end', (_) {});

  Future<void> resume(String id) => _api.post('introductions/$id/resume', (_) {});

  Future<IntroMessage> send(String id, String body) => _api.post(
    'introductions/$id/messages',
    (d) => IntroMessage.fromJson(asMap(d)),
    body: {'body': body},
  );

  /// Sends the reason and the latest messages to the community's admins.
  Future<void> report(String id, String reason, String details) => _api.post(
    'introductions/$id/report',
    (_) {},
    body: {'reason': reason, if (details.isNotEmpty) 'details': details},
  );
}

@Riverpod(keepAlive: true)
IntroductionsRepository introductionsRepository(Ref ref) =>
    IntroductionsRepository(ref.watch(memberApiProvider));

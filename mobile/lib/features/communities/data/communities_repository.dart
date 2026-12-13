import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/communities/domain/community_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'communities_repository.g.dart';

class CommunitiesRepository {
  const CommunitiesRepository(this._api);

  final MemberApi _api;

  /// Every active group, each with where the member stands.
  Future<List<Community>> all() => _api.get('communities', (d) => listOf(d, Community.fromJson));

  Future<Community> byId(String id) =>
      _api.get('communities/$id', (d) => Community.fromJson(asMap(d)));

  /// Asks to join. Some groups let people straight in; read the group again to see which.
  Future<void> join(String id) => _api.post('communities/$id/join', (_) {});

  /// Leaves, or takes back a request that is still waiting.
  Future<void> leave(String id) => _api.delete('communities/$id/membership');

  /// Approved members. Only members of the group may see them.
  Future<List<CommunityMember>> members(String id) =>
      _api.get('communities/$id/members', (d) => listOf(d, CommunityMember.fromJson));

  /// Requests waiting for a leader's decision. Leaders only.
  Future<List<JoinRequest>> joinRequests(String id) =>
      _api.get('communities/$id/join-requests', (d) => listOf(d, JoinRequest.fromJson));

  Future<void> decide(String id, String membershipId, {required bool approve}) => _api.post(
    'communities/$id/join-requests/$membershipId/${approve ? 'approve' : 'reject'}',
    (_) {},
  );

  /// Takes a member out of the group. Leaders only, and never another leader.
  Future<void> remove(String id, String memberId) =>
      _api.delete('communities/$id/members/$memberId');
}

@Riverpod(keepAlive: true)
CommunitiesRepository communitiesRepository(Ref ref) =>
    CommunitiesRepository(ref.watch(memberApiProvider));

import 'package:alumunion_app/features/communities/data/communities_repository.dart';
import 'package:alumunion_app/features/communities/domain/community_models.dart';
import 'package:alumunion_app/features/events/data/events_repository.dart';
import 'package:alumunion_app/features/events/domain/event_models.dart';
import 'package:alumunion_app/features/forum/presentation/forum_providers.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'communities_providers.g.dart';

@riverpod
Future<List<Community>> communityList(Ref ref) => ref.watch(communitiesRepositoryProvider).all();

@riverpod
Future<Community> community(Ref ref, String id) =>
    ref.watch(communitiesRepositoryProvider).byId(id);

@riverpod
Future<List<CommunityMember>> communityMembers(Ref ref, String id) =>
    ref.watch(communitiesRepositoryProvider).members(id);

@riverpod
Future<List<JoinRequest>> communityJoinRequests(Ref ref, String id) =>
    ref.watch(communitiesRepositoryProvider).joinRequests(id);

/// The group's next few events.
@riverpod
Future<List<AlumniEvent>> communityEvents(Ref ref, String id) async =>
    (await ref
            .watch(eventsRepositoryProvider)
            .list(EventListKind.upcoming, pageSize: 3, communityId: id))
        .items;

/// Joining, leaving and a leader's decisions, each followed by the reads they change.
@Riverpod(keepAlive: true)
CommunityActions communityActions(Ref ref) => CommunityActions(ref);

class CommunityActions {
  CommunityActions(this._ref);

  final Ref _ref;

  CommunitiesRepository get _repo => _ref.read(communitiesRepositoryProvider);

  void _changed(String id) {
    _ref
      ..invalidate(communityProvider(id))
      ..invalidate(communityListProvider)
      ..invalidate(communityMembersProvider(id))
      // What a member sees elsewhere (feed, forum) widens or narrows with their groups.
      ..invalidate(threadListProvider)
      ..invalidate(homeFeedProvider);
  }

  /// Asks to join and returns the group as it now stands, so the caller can say "You're in" or "Request sent".
  Future<Community> join(String id) async {
    await _repo.join(id);
    _changed(id);
    return await _ref.read(communityProvider(id).future);
  }

  Future<void> leave(String id) async {
    await _repo.leave(id);
    _changed(id);
  }

  Future<void> decide(String id, String membershipId, {required bool approve}) async {
    await _repo.decide(id, membershipId, approve: approve);
    _ref.invalidate(communityJoinRequestsProvider(id));
    _changed(id);
  }

  Future<void> remove(String id, String memberId) async {
    await _repo.remove(id, memberId);
    _changed(id);
  }
}

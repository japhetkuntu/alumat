import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/features/mentorship/data/mentorship_repository.dart';
import 'package:alumunion_app/features/mentorship/domain/mentorship_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'mentorship_providers.g.dart';

@riverpod
class MentorList extends _$MentorList {
  @override
  Future<PagedList<MentorProfile>> build(String search) async =>
      PagedList.first(await ref.watch(mentorshipRepositoryProvider).mentors(search: search));

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(mentorshipRepositoryProvider).mentors(search: search, page: page),
  );
}

@riverpod
Future<MentorProfile?> myMentorProfile(Ref ref) =>
    ref.watch(mentorshipRepositoryProvider).myProfile();

@riverpod
Future<List<MentorshipRequest>> myMentorshipRequests(Ref ref) async =>
    (await ref.watch(mentorshipRepositoryProvider).myRequests()).items;

/// Requests to the member as a mentor; empty when they have no mentor profile.
@riverpod
Future<List<MentorshipRequest>> incomingMentorshipRequests(Ref ref) async {
  final profile = await ref.watch(myMentorProfileProvider.future);
  if (profile == null) return const [];
  return (await ref.watch(mentorshipRepositoryProvider).incoming()).items;
}

/// Sending, applying and deciding, each followed by the reads it changes.
@Riverpod(keepAlive: true)
MentorshipActions mentorshipActions(Ref ref) => MentorshipActions(ref);

class MentorshipActions {
  MentorshipActions(this._ref);

  final Ref _ref;

  MentorshipRepository get _repo => _ref.read(mentorshipRepositoryProvider);

  Future<void> request(MentorProfile mentor, {required String area, String message = ''}) async {
    await _repo.request(mentorProfileId: mentor.id, area: area, message: message);
    _ref.invalidate(myMentorshipRequestsProvider);
  }

  Future<void> apply({
    required String area,
    required String bio,
    required int maxMentees,
    String linkedInUrl = '',
    String phone = '',
  }) async {
    await _repo.applyToMentor(
      area: area,
      bio: bio,
      maxMentees: maxMentees,
      linkedInUrl: linkedInUrl,
      phone: phone,
    );
    _ref.invalidate(myMentorProfileProvider);
  }

  Future<void> decide(MentorshipRequest request, {required bool accept}) async {
    await _repo.decide(request.id, accept: accept);
    _ref
      ..invalidate(incomingMentorshipRequestsProvider)
      // Accepting takes a place, which changes the profile's count and the mentor list.
      ..invalidate(myMentorProfileProvider)
      ..invalidate(mentorListProvider);
  }
}

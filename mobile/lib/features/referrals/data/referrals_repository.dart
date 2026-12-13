import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/referrals/domain/referral_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'referrals_repository.g.dart';

class ReferralsRepository {
  const ReferralsRepository(this._api);

  final MemberApi _api;

  /// The member's code (made on first look), points and rank.
  Future<ReferralInfo> info() => _api.get('referrals', (d) => ReferralInfo.fromJson(asMap(d)));

  /// Everyone the member has invited, newest first.
  Future<List<Referral>> mine() => _api.get('referrals/list', (d) => listOf(d, Referral.fromJson));

  /// The community's top twenty referrers.
  Future<List<ReferrerStanding>> leaderboard() =>
      _api.get('referrals/leaderboard', (d) => listOf(d, ReferrerStanding.fromJson));

  /// Emails an invitation with the member's link. The server answers the same way whether or not the address
  /// is already a member's, so its message is shown as it comes.
  Future<String> invite(String email) => _api.post(
    'referrals/invite',
    (d) => asMap(d)['message'] as String? ?? 'Invitation sent.',
    body: {'email': email.trim()},
  );
}

@Riverpod(keepAlive: true)
ReferralsRepository referralsRepository(Ref ref) =>
    ReferralsRepository(ref.watch(memberApiProvider));

import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_repository.g.dart';

class HomeRepository {
  const HomeRepository(this._api);

  final MemberApi _api;

  Future<MemberProfile> profile() => _api.get('auth/me', (d) => MemberProfile.fromJson(asMap(d)));

  Future<MembershipStatus> membership() =>
      _api.get('contributions/membership/status', (d) => MembershipStatus.fromJson(asMap(d)));

  Future<List<Campaign>> unpaidDues() =>
      _api.get('contributions/membership/current-unpaid', (d) => listOf(d, Campaign.fromJson));

  Future<ContributionSummary> contributionSummary() =>
      _api.get('contributions/summary', (d) => ContributionSummary.fromJson(asMap(d)));

  Future<List<FeedItem>> feed() =>
      _api.get('home/feed', (d) => listOf(asMap(d)['items'], FeedItem.fromJson));
}

@Riverpod(keepAlive: true)
HomeRepository homeRepository(Ref ref) => HomeRepository(ref.watch(memberApiProvider));

import 'package:alumunion_app/features/referrals/data/referrals_repository.dart';
import 'package:alumunion_app/features/referrals/domain/referral_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'referrals_providers.g.dart';

@riverpod
Future<ReferralInfo> referralInfo(Ref ref) => ref.watch(referralsRepositoryProvider).info();

@riverpod
Future<List<Referral>> myReferrals(Ref ref) => ref.watch(referralsRepositoryProvider).mine();

@riverpod
Future<List<ReferrerStanding>> referralLeaderboard(Ref ref) =>
    ref.watch(referralsRepositoryProvider).leaderboard();

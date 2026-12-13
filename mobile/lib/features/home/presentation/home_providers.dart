import 'package:alumunion_app/features/home/data/home_repository.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_providers.g.dart';

// Each part of Home loads on its own, so one slow or failing call never blanks the screen.

@Riverpod(keepAlive: true)
Future<MemberProfile> myProfile(Ref ref) => ref.watch(homeRepositoryProvider).profile();

@riverpod
Future<MembershipStatus> membershipStatus(Ref ref) =>
    ref.watch(homeRepositoryProvider).membership();

@riverpod
Future<List<Campaign>> unpaidDues(Ref ref) => ref.watch(homeRepositoryProvider).unpaidDues();

@riverpod
Future<ContributionSummary> contributionSummary(Ref ref) =>
    ref.watch(homeRepositoryProvider).contributionSummary();

@riverpod
Future<List<FeedItem>> homeFeed(Ref ref) => ref.watch(homeRepositoryProvider).feed();

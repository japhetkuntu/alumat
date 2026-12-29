import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/features/give/data/give_repository.dart';
import 'package:alumunion_app/features/give/domain/give_models.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:alumunion_app/features/home/presentation/home_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'give_providers.g.dart';

/// Open dues and fundraisers, dues first, then the ones the member has not given to yet.
@riverpod
Future<List<Campaign>> openCampaigns(Ref ref) async {
  final all = await ref.watch(giveRepositoryProvider).campaigns();
  final paid =
      ref.watch(contributionSummaryProvider).value?.paidCampaignIds.toSet() ?? const <String>{};
  int rank(Campaign c) => (c.isMembershipCampaign ? 0 : 2) + (paid.contains(c.id) ? 1 : 0);
  return all.where((c) => c.isOpen).toList()..sort((a, b) => rank(a).compareTo(rank(b)));
}

@riverpod
Future<Campaign> campaignDetail(Ref ref, String id) =>
    ref.watch(giveRepositoryProvider).campaign(id);

@riverpod
Future<DuesOptions> duesOptions(Ref ref, String campaignId) =>
    ref.watch(giveRepositoryProvider).duesOptions(campaignId);

@riverpod
class PaymentHistory extends _$PaymentHistory {
  @override
  Future<PagedList<Contribution>> build() async =>
      PagedList.first(await ref.watch(giveRepositoryProvider).contributions());

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(giveRepositoryProvider).contributions(page: page),
  );
}

/// The member's latest payment towards each campaign, from what has loaded of their history.
@riverpod
Map<String, Contribution> latestPaymentByCampaign(Ref ref) {
  final items = ref.watch(paymentHistoryProvider).value?.items ?? const <Contribution>[];
  final latest = <String, Contribution>{};
  for (final c in items.where((c) => !c.isRejected)) {
    final seen = latest[c.campaignId];
    if (seen == null || c.createdAt.isAfter(seen.createdAt)) latest[c.campaignId] = c;
  }
  return latest;
}

/// After a payment, everything that shows money or dues may have changed.
void refreshAfterPayment(WidgetRef ref) => ref
  ..invalidate(openCampaignsProvider)
  ..invalidate(campaignDetailProvider)
  ..invalidate(duesOptionsProvider)
  ..invalidate(paymentHistoryProvider)
  ..invalidate(unpaidDuesProvider)
  ..invalidate(contributionSummaryProvider)
  ..invalidate(membershipStatusProvider);

import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/features/businesses/data/businesses_repository.dart';
import 'package:alumunion_app/features/businesses/domain/business_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'businesses_providers.g.dart';

@riverpod
class BusinessList extends _$BusinessList {
  @override
  Future<PagedList<BusinessListing>> build(String search) async =>
      PagedList.first(await ref.watch(businessesRepositoryProvider).list(search: search));

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(businessesRepositoryProvider).list(search: search, page: page),
  );
}

@riverpod
Future<BusinessListing> business(Ref ref, String id) =>
    ref.watch(businessesRepositoryProvider).byId(id);

/// This member's own listing, or null when they haven't listed one.
@riverpod
Future<BusinessListing?> myBusiness(Ref ref) => ref.watch(businessesRepositoryProvider).mine();

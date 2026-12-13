import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/features/store/data/cart.dart';
import 'package:alumunion_app/features/store/data/store_repository.dart';
import 'package:alumunion_app/features/store/domain/store_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'store_providers.g.dart';

@riverpod
class StoreProducts extends _$StoreProducts {
  @override
  Future<PagedList<StoreProduct>> build() async =>
      PagedList.first(await ref.watch(storeRepositoryProvider).products());

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(storeRepositoryProvider).products(page: page),
  );
}

@riverpod
Future<StoreProduct> storeProduct(Ref ref, String id) =>
    ref.watch(storeRepositoryProvider).product(id);

@riverpod
class MyOrders extends _$MyOrders {
  @override
  Future<PagedList<StoreOrder>> build() async =>
      PagedList.first(await ref.watch(storeRepositoryProvider).orders());

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(storeRepositoryProvider).orders(page: page),
  );
}

/// How many things are in the cart, for the cart button.
@riverpod
int cartCount(Ref ref) => ref.watch(cartProvider).fold(0, (n, l) => n + l.quantity);

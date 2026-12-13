import 'package:alumunion_app/core/api/member_api.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

/// A list loaded a page at a time. The first page is the provider's own loading state; later
/// pages load in the background and a failure there keeps what is already shown.
class PagedList<T> {
  const PagedList({
    required this.items,
    required this.page,
    required this.hasMore,
    this.totalCount = 0,
    this.loadingMore = false,
    this.loadMoreError,
  });

  factory PagedList.first(Paged<T> page) => PagedList(
    items: page.items,
    page: page.page,
    hasMore: page.hasMore,
    totalCount: page.totalCount,
  );

  final List<T> items;
  final int page;
  final bool hasMore;
  final int totalCount;
  final bool loadingMore;
  final Object? loadMoreError;

  PagedList<T> copyWith({
    List<T>? items,
    int? page,
    bool? hasMore,
    bool? loadingMore,
    Object? loadMoreError,
  }) => PagedList(
    items: items ?? this.items,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    totalCount: totalCount,
    loadingMore: loadingMore ?? this.loadingMore,
    loadMoreError: loadMoreError,
  );
}

/// Loads the page after [current] and returns the list to show next. Call it with the notifier's
/// state setter: `await loadNextPage(state.value, (s) => state = AsyncData(s), fetch)`.
Future<void> loadNextPage<T>(
  PagedList<T>? current,
  void Function(PagedList<T>) emit,
  Future<Paged<T>> Function(int page) fetch,
) async {
  if (current == null || !current.hasMore || current.loadingMore) return;
  emit(current.copyWith(loadingMore: true));
  try {
    final next = await fetch(current.page + 1);
    emit(
      current.copyWith(
        items: [...current.items, ...next.items],
        page: next.page,
        hasMore: next.hasMore,
        loadingMore: false,
      ),
    );
  } on Object catch (e) {
    emit(current.copyWith(loadingMore: false, loadMoreError: e));
  }
}

extension AsyncPagedList<T> on AsyncValue<PagedList<T>> {
  List<T> get itemsOrEmpty => value?.items ?? const [];
}

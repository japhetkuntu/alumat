import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/features/notifications/data/notifications_repository.dart';
import 'package:alumunion_app/features/notifications/domain/notification_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'notifications_providers.g.dart';

@riverpod
class NotificationList extends _$NotificationList {
  @override
  Future<PagedList<AppNotification>> build() async =>
      PagedList.first(await ref.watch(notificationsRepositoryProvider).list());

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(notificationsRepositoryProvider).list(page: page),
  );

  /// Shows [id] as read straight away; the server catches up in the background.
  Future<void> markRead(String id) async {
    final current = state.value;
    if (current == null) return;
    final target = current.items.where((n) => n.id == id && !n.isRead);
    if (target.isEmpty) return;
    state = AsyncData(
      current.copyWith(
        items: [
          for (final n in current.items)
            if (n.id == id) n.copyWith(isRead: true) else n,
        ],
      ),
    );
    ref.read(unreadNotificationsProvider.notifier).decrement();
    try {
      await ref.read(notificationsRepositoryProvider).markRead(id);
    } on Object {
      // Left as read on screen: it was opened, and the next refresh shows the truth.
    }
    // The count shown so far was a guess; the server's own is now up to date.
    ref.invalidate(unreadNotificationsProvider);
  }

  Future<void> markAllRead() async {
    await ref.read(notificationsRepositoryProvider).markAllRead();
    final current = state.value;
    if (current != null) {
      state = AsyncData(
        current.copyWith(items: [for (final n in current.items) n.copyWith(isRead: true)]),
      );
    }
    ref.read(unreadNotificationsProvider.notifier).clear();
  }
}

/// How many notifications the member hasn't opened, for the badges.
@Riverpod(keepAlive: true)
class UnreadNotifications extends _$UnreadNotifications {
  @override
  Future<int> build() => ref.watch(notificationsRepositoryProvider).unreadCount();

  void decrement() {
    final n = state.value;
    if (n != null && n > 0) state = AsyncData(n - 1);
  }

  void clear() => state = const AsyncData(0);
}

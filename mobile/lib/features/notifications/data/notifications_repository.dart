import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/notifications/domain/notification_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'notifications_repository.g.dart';

class NotificationsRepository {
  const NotificationsRepository(this._api);

  final MemberApi _api;

  Future<Paged<AppNotification>> list({int page = 1, int pageSize = 20}) => _api.get(
    'notifications',
    (d) => Paged.fromJson(d, AppNotification.fromJson),
    query: {'page': page, 'pageSize': pageSize},
  );

  Future<int> unreadCount() =>
      _api.get('notifications/unread-count', (d) => (d as num?)?.toInt() ?? 0);

  Future<void> markRead(String id) => _api.put('notifications/$id/read', (_) {});

  Future<void> markAllRead() => _api.put('notifications/read-all', (_) {});
}

@Riverpod(keepAlive: true)
NotificationsRepository notificationsRepository(Ref ref) =>
    NotificationsRepository(ref.watch(memberApiProvider));

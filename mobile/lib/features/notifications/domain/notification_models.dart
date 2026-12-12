import 'package:freezed_annotation/freezed_annotation.dart';

part 'notification_models.freezed.dart';
part 'notification_models.g.dart';

/// A message the community sent to the member, as shown in the bell.
@freezed
abstract class AppNotification with _$AppNotification {
  const factory AppNotification({
    required String id,
    required DateTime createdAt,
    @Default('') String title,
    @Default('') String body,
    @Default('') String type,
    @Default(false) bool isRead,
    String? actionUrl,
    String? relatedEntityId,
    String? relatedEntityType,
  }) = _AppNotification;

  factory AppNotification.fromJson(Map<String, dynamic> json) => _$AppNotificationFromJson(json);
}

import 'package:alumunion_app/features/profile/data/profile_repository.dart';
import 'package:alumunion_app/features/profile/domain/profile_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'profile_providers.g.dart';

/// The member's notification switches. Each change shows at once and is saved straight away;
/// if saving fails, the switch goes back and the error is passed on for the screen to show.
@riverpod
class NotificationSettings extends _$NotificationSettings {
  @override
  Future<NotificationPreferences> build() => ref.watch(profileRepositoryProvider).preferences();

  Future<void> change(NotificationPreferences next) async {
    final before = state.value;
    if (before == null) return;
    state = AsyncData(next);
    try {
      state = AsyncData(await ref.read(profileRepositoryProvider).savePreferences(next));
    } on Object {
      state = AsyncData(before);
      rethrow;
    }
  }
}

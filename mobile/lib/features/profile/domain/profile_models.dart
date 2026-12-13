import 'package:freezed_annotation/freezed_annotation.dart';

part 'profile_models.freezed.dart';
part 'profile_models.g.dart';

/// Which messages the member wants from the community.
@freezed
abstract class NotificationPreferences with _$NotificationPreferences {
  const factory NotificationPreferences({
    @Default(true) bool membershipReminders,
    @Default(true) bool campaignAlerts,
    @Default(true) bool eventReminders,
    @Default(true) bool jobAlerts,
    @Default(true) bool classNoteAlerts,
    @Default(true) bool spotlightAlerts,
    @Default(true) bool engagementMessages,
    @Default(false) bool smsAlerts,
    @Default('Weekly') String digestFrequency,
  }) = _NotificationPreferences;

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) =>
      _$NotificationPreferencesFromJson(json);
}

/// The parts of the profile a member edits in the app. A field left null is not sent, so the
/// server keeps what it has.
@freezed
abstract class ProfileChanges with _$ProfileChanges {
  const factory ProfileChanges({
    String? phone,
    String? jobTitle,
    String? company,
    String? location,
    String? linkedInUrl,
    String? bio,
    bool? showEmailOnDirectory,
    bool? showPhoneOnDirectory,
    bool? showCompanyOnDirectory,
    bool? showBioOnDirectory,
    bool? allowIntroductions,
  }) = _ProfileChanges;
}

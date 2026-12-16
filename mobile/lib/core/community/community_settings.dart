import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'community_settings.g.dart';

/// The parts of a community's setup that change what the app shows.
class CommunitySettings {
  const CommunitySettings({
    this.disabledFeatures = const {},
    this.isAlumni = true,
    this.hasGraduationYears = true,
    this.cohortLabel,
    this.smsEnabled = true,
  });

  factory CommunitySettings.fromJson(Object? data) {
    final json = asMap(data);
    final type = json['organizationType'] as String? ?? 'Alumni';
    final yearMode =
        json['graduationYearMode'] as String? ?? (type == 'Community' ? 'Off' : 'Required');
    return CommunitySettings(
      disabledFeatures: {
        ...(json['disabledFeatures'] as List<dynamic>? ?? const []).cast<String>(),
      },
      isAlumni: type != 'Community',
      hasGraduationYears: yearMode != 'Off',
      cohortLabel: json['cohortLabel'] as String?,
      smsEnabled: json['smsNotificationsEnabled'] as bool? ?? true,
    );
  }

  final Set<String> disabledFeatures;
  final bool isAlumni;
  final bool hasGraduationYears;
  final String? cohortLabel;

  /// Whether the community sends text messages, so members may choose to get them.
  final bool smsEnabled;

  bool has(Feature feature) => !disabledFeatures.contains(feature.key);

  /// How a member's year reads: "Class of 2020", or the community's own word.
  String yearLabel(int year) =>
      cohortLabel == null || cohortLabel!.isEmpty ? 'Class of $year' : '$cohortLabel $year';
}

/// The features the app shows, by the keys the API uses.
enum Feature {
  contributions('Contributions'),
  events('Events'),
  news('News'),
  directory('Directory'),
  alumniMap('AlumniMap'),
  jobs('Jobs'),
  forum('Forum'),
  communities('Communities'),
  introductions('Introductions'),
  mentorship('Mentorship'),
  polls('Polls'),
  resources('Resources'),
  photoAlbums('PhotoAlbums'),
  spotlights('Spotlights'),
  leaderboard('Leaderboard'),
  referrals('Referrals'),
  calendar('Calendar'),
  store('Store'),
  services('Services'),
  businessDirectory('BusinessDirectory');

  Feature(this.key);
  final String key;
}

/// The current community's settings. While they load, or if they fail, everything counts as
/// switched on, so each screen falls back to its own error handling instead of going blank.
@Riverpod(keepAlive: true)
Future<CommunitySettings> communitySettings(Ref ref) =>
    ref.watch(memberApiProvider).get('public/institution/theme', CommunitySettings.fromJson);

extension CommunitySettingsWhenReady on AsyncValue<CommunitySettings> {
  CommunitySettings get orDefault => value ?? const CommunitySettings();
}

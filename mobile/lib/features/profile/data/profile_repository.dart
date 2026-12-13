import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:alumunion_app/features/profile/domain/profile_models.dart';
import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'profile_repository.g.dart';

class ProfileRepository {
  const ProfileRepository(this._api);

  final MemberApi _api;

  /// Saves [changes] and, if given, a new photo. The API takes a form here, as the web sends it.
  Future<MemberProfile> update(ProfileChanges changes, {String? photoPath}) async {
    final fields = <String, Object?>{
      'Phone': changes.phone,
      'JobTitle': changes.jobTitle,
      'Company': changes.company,
      'Location': changes.location,
      'LinkedInUrl': changes.linkedInUrl,
      'Bio': changes.bio,
      'ShowEmailOnDirectory': changes.showEmailOnDirectory,
      'ShowPhoneOnDirectory': changes.showPhoneOnDirectory,
      'ShowCompanyOnDirectory': changes.showCompanyOnDirectory,
      'ShowBioOnDirectory': changes.showBioOnDirectory,
      'AllowIntroductions': changes.allowIntroductions,
    }..removeWhere((_, v) => v == null);
    final form = FormData.fromMap({
      for (final e in fields.entries) e.key: '${e.value}',
      if (photoPath != null) 'ProfilePicture': await MultipartFile.fromFile(photoPath),
    });
    return await _api.put('auth/me', (d) => MemberProfile.fromJson(asMap(d)), body: form);
  }

  Future<NotificationPreferences> preferences() =>
      _api.get('notificationpreferences', (d) => NotificationPreferences.fromJson(asMap(d)));

  Future<NotificationPreferences> savePreferences(NotificationPreferences p) => _api.put(
    'notificationpreferences',
    (d) => NotificationPreferences.fromJson(asMap(d)),
    body: p.toJson(),
  );

  Future<void> changePassword({required String current, required String next}) => _api.put(
    'auth/changepassword',
    (_) {},
    body: {'currentPassword': current, 'newPassword': next},
  );

  Future<void> deleteAccount() =>
      _api.post('auth/me/delete', (_) {}, body: {'confirmation': 'DELETE'});
}

@Riverpod(keepAlive: true)
ProfileRepository profileRepository(Ref ref) => ProfileRepository(ref.watch(memberApiProvider));

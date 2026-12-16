import 'package:alumunion_app/core/api/api_clients.dart';
import 'package:alumunion_app/core/push/push_messaging.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'device_registration.g.dart';

/// Takes this phone off an account's push list as the member signs out of it.
///
/// Uses the client without sign-in handling and passes the account's token itself: this runs while
/// the session is being removed, so it must not depend on the session.
class DeviceRegistration {
  const DeviceRegistration(this._ref);

  final Ref _ref;

  /// [othersRemain] when the phone is still signed in to other communities, which go on using
  /// its token.
  Future<void> remove(Session session, {required bool othersRemain}) async {
    final messaging = _ref.read(pushMessagingProvider);
    if (messaging is NoPushMessaging) return;
    const wait = Duration(seconds: 4);
    var removed = false;
    try {
      final token = await messaging.existingToken().timeout(wait);
      if (token != null) {
        await _ref
            .read(institutionPublicClientProvider(session.institution.slug))
            .delete<dynamic>(
              'devicetokens',
              data: {'token': token},
              options: Options(headers: {'Authorization': 'Bearer ${session.tokens.accessToken}'}),
            )
            .timeout(wait);
        removed = true;
      }
    } on Object catch (e) {
      debugPrint('Could not take this phone off the push list: $e');
    }
    if (removed && othersRemain) return;
    // The last account out, or the server wasn't reached: a forgotten token receives nothing, and
    // any account still signed in registers a new one. Signing out never waits long for this.
    await messaging.forget().timeout(wait, onTimeout: () {});
  }
}

@Riverpod(keepAlive: true)
DeviceRegistration deviceRegistration(Ref ref) => DeviceRegistration(ref);

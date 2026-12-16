// The token API, deprecated in favour of installation ids: the server sends to FCM tokens.
// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'push_messaging.g.dart';

/// The phone's side of push notifications. Behind an interface so the rest of the app, and its
/// tests, never touch Firebase.
abstract interface class PushMessaging {
  /// Asks for permission if it hasn't been asked, and returns this phone's token: null when the
  /// member said no, or the phone can't get one.
  Future<String?> token();

  /// The token this phone already has, without asking for anything.
  Future<String?> existingToken();

  /// Gives up the token, so nothing sent to it arrives.
  Future<void> forget();

  Stream<String> get tokenChanges;

  /// The data of each notification the member taps, including the one that launched the app.
  Stream<Map<String, Object?>> get taps;

  /// Fires when a notification arrives while the app is open.
  Stream<void> get arrivals;
}

/// For builds with no Firebase settings: everything works except push.
class NoPushMessaging implements PushMessaging {
  const NoPushMessaging();

  @override
  Future<String?> token() async => null;

  @override
  Future<String?> existingToken() async => null;

  @override
  Future<void> forget() async {}

  @override
  Stream<String> get tokenChanges => const Stream.empty();

  @override
  Stream<Map<String, Object?>> get taps => const Stream.empty();

  @override
  Stream<void> get arrivals => const Stream.empty();
}

/// Firebase Cloud Messaging. Its settings come from `env/<flavor>.json` like the rest of the app's
/// configuration, so there are no Google config files to keep in the native projects.
class FirebasePushMessaging implements PushMessaging {
  FirebasePushMessaging(this._options);

  /// The settings for this platform, or null when the build was given none.
  static FirebaseOptions? optionsFromEnvironment() {
    const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
    const senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
    final (appId, apiKey) = switch (defaultTargetPlatform) {
      TargetPlatform.iOS => (
        const String.fromEnvironment('FIREBASE_IOS_APP_ID'),
        const String.fromEnvironment('FIREBASE_IOS_API_KEY'),
      ),
      TargetPlatform.android => (
        const String.fromEnvironment('FIREBASE_ANDROID_APP_ID'),
        const String.fromEnvironment('FIREBASE_ANDROID_API_KEY'),
      ),
      _ => ('', ''),
    };
    if ([projectId, senderId, appId, apiKey].contains('')) return null;
    return FirebaseOptions(
      apiKey: apiKey,
      appId: appId,
      messagingSenderId: senderId,
      projectId: projectId,
      iosBundleId: defaultTargetPlatform == TargetPlatform.iOS ? 'com.alumunion.app' : null,
    );
  }

  final FirebaseOptions _options;

  late final Future<FirebaseMessaging> _ready = _start();

  Future<FirebaseMessaging> _start() async {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: _options);
    final messaging = FirebaseMessaging.instance;
    // iOS shows nothing while the app is open unless told to.
    await messaging.setForegroundNotificationPresentationOptions(alert: true, sound: true);
    return messaging;
  }

  @override
  Future<String?> token() async {
    try {
      final messaging = await _ready;
      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return null;
      return await messaging.getToken();
    } on Object catch (e) {
      debugPrint('Push is unavailable: $e');
      return null;
    }
  }

  @override
  Future<String?> existingToken() async {
    try {
      return await (await _ready).getToken();
    } on Object {
      return null;
    }
  }

  @override
  Future<void> forget() async {
    try {
      await (await _ready).deleteToken();
    } on Object {
      // Offline: the server side is switched off separately.
    }
  }

  @override
  Stream<String> get tokenChanges async* {
    yield* (await _ready).onTokenRefresh;
  }

  @override
  Stream<Map<String, Object?>> get taps async* {
    final messaging = await _ready;
    final launchedBy = await messaging.getInitialMessage();
    if (launchedBy != null) yield launchedBy.data;
    yield* FirebaseMessaging.onMessageOpenedApp.map((m) => m.data);
  }

  @override
  Stream<void> get arrivals async* {
    await _ready;
    yield* FirebaseMessaging.onMessage.map((_) {});
  }
}

@Riverpod(keepAlive: true)
PushMessaging pushMessaging(Ref ref) {
  final options = FirebasePushMessaging.optionsFromEnvironment();
  return options == null ? const NoPushMessaging() : FirebasePushMessaging(options);
}

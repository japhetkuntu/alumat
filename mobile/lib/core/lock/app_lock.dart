import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_lock.g.dart';

/// The phone's own lock (Face ID, fingerprint, passcode), and whether the member asked the app
/// to use it. The choice belongs to the phone, not to an account or a community.
abstract interface class AppLockDevice {
  /// What to call the phone's lock, or null when it has none set up.
  Future<String?> method();

  /// Asks the person to prove it's them. False when they cancel or fail.
  Future<bool> authenticate(String reason);

  Future<bool> readEnabled();
  Future<void> writeEnabled({required bool enabled});
}

class PlatformAppLockDevice implements AppLockDevice {
  PlatformAppLockDevice();

  static const _key = 'app_lock.v1';
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );
  final _auth = LocalAuthentication();

  @override
  Future<String?> method() async {
    try {
      if (!await _auth.isDeviceSupported()) return null;
      if (!Platform.isIOS) return 'fingerprint or screen lock';
      final kinds = await _auth.getAvailableBiometrics();
      if (kinds.contains(BiometricType.face)) return 'Face ID';
      if (kinds.contains(BiometricType.fingerprint)) return 'Touch ID';
      return 'passcode';
    } on Object {
      return null;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        sensitiveTransaction: false,
        persistAcrossBackgrounding: true,
      );
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> readEnabled() async {
    try {
      return await _storage.read(key: _key) == 'on';
    } on Object {
      return false;
    }
  }

  @override
  Future<void> writeEnabled({required bool enabled}) =>
      enabled ? _storage.write(key: _key, value: 'on') : _storage.delete(key: _key);
}

@Riverpod(keepAlive: true)
AppLockDevice appLockDevice(Ref ref) => PlatformAppLockDevice();

@riverpod
Future<String?> appLockMethod(Ref ref) => ref.watch(appLockDeviceProvider).method();

/// Whether the app asks for the phone's lock when it opens.
@Riverpod(keepAlive: true)
class AppLockEnabled extends _$AppLockEnabled {
  @override
  Future<bool> build() => ref.watch(appLockDeviceProvider).readEnabled();

  /// Turns the lock on or off, once the person has proved it's them. False if they didn't.
  Future<bool> change({required bool enabled}) async {
    final device = ref.read(appLockDeviceProvider);
    final ok = await device.authenticate(
      enabled
          ? 'Confirm it’s you to turn on the app lock'
          : 'Confirm it’s you to turn off the app lock',
    );
    if (!ok) return false;
    await device.writeEnabled(enabled: enabled);
    state = AsyncData(enabled);
    return true;
  }
}

import 'dart:convert';

import 'package:alumunion_app/core/session/session.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'session_store.g.dart';

/// Keeps sessions (tokens included) in the Keychain on iOS and the Keystore on Android.
abstract interface class SessionStore {
  Future<SessionState> read();
  Future<void> write(SessionState state);
}

class SecureSessionStore implements SessionStore {
  SecureSessionStore(this._storage);

  static const _key = 'sessions.v1';
  final FlutterSecureStorage _storage;

  @override
  Future<SessionState> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return const SessionState();
    try {
      return decodeSessionState(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      // Unreadable (an older format, or corrupted): start signed out rather than crash.
      await _storage.delete(key: _key);
      return const SessionState();
    }
  }

  @override
  Future<void> write(SessionState state) =>
      _storage.write(key: _key, value: jsonEncode(encodeSessionState(state)));
}

Map<String, dynamic> encodeSessionState(SessionState state) => {
  'current': state.currentInstitutionId,
  'last': state.lastInstitution?.toJson(),
  'sessions': state.sessions.map((s) => s.toJson()).toList(),
};

SessionState decodeSessionState(Map<String, dynamic> json) => SessionState(
  currentInstitutionId: json['current'] as String?,
  lastInstitution: json['last'] is Map<String, dynamic>
      ? InstitutionSummary.fromJson(json['last'] as Map<String, dynamic>)
      : null,
  sessions: (json['sessions'] as List<dynamic>? ?? const [])
      .map((e) => Session.fromJson(e as Map<String, dynamic>))
      .toList(),
);

@Riverpod(keepAlive: true)
SessionStore sessionStore(Ref ref) => SecureSessionStore(
  const FlutterSecureStorage(
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  ),
);

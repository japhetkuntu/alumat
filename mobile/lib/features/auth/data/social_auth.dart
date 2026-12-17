import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

enum SocialProvider {
  apple('Apple'),
  google('Google');

  SocialProvider(this.label);

  final String label;
}

/// What Apple or Google hands back for the account the person picked. Only [idToken] is proof of
/// anything, and only to the server, which verifies it; the rest is for filling in the screen.
class SocialCredential {
  const SocialCredential({
    required this.provider,
    required this.idToken,
    required this.email,
    this.nonce,
    this.firstName,
    this.lastName,
  });

  final SocialProvider provider;
  final String idToken;
  final String email;

  /// Apple only: what the token was bound to, which the server checks.
  final String? nonce;

  /// Apple only, and only the first time someone uses it with this app.
  final String? firstName;
  final String? lastName;

  /// The fields that prove the email to the API.
  Map<String, Object?> get proof => {'idToken': idToken, 'nonce': ?nonce};
}

/// Asking the phone for an account. An interface, so tests never touch the plugins.
abstract interface class SocialAuth {
  /// Shows the provider's sheet. Null when the person closed it without choosing.
  Future<SocialCredential?> pickAccount();
}

class NativeGoogleAuth implements SocialAuth {
  NativeGoogleAuth({required this.serverClientId, this.iosClientId});

  /// The web OAuth client the API verifies tokens against.
  final String serverClientId;

  /// The iOS app's own OAuth client. Android has one too, but Google finds it by the app's
  /// package name and signing key, so it is never passed here.
  final String? iosClientId;

  /// Settings come from `env/<flavor>.json`. Null when this build has none, and the app then
  /// offers no Google button at all.
  static NativeGoogleAuth? fromEnvironment() {
    const server = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');
    const ios = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');
    if (server.isEmpty || (Platform.isIOS && ios.isEmpty)) return null;
    return NativeGoogleAuth(serverClientId: server, iosClientId: Platform.isIOS ? ios : null);
  }

  Future<void>? _ready;

  @override
  Future<SocialCredential?> pickAccount() async {
    final google = GoogleSignIn.instance;
    await (_ready ??= google.initialize(clientId: iosClientId, serverClientId: serverClientId));
    // So the picker is offered every time, rather than silently reusing the last account.
    await google.signOut();
    try {
      final account = await google.authenticate();
      final token = account.authentication.idToken;
      if (token == null) throw StateError('Google returned no ID token');
      return SocialCredential(
        provider: SocialProvider.google,
        idToken: token,
        email: account.email.toLowerCase(),
      );
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return null;
      }
      rethrow;
    }
  }
}

class NativeAppleAuth implements SocialAuth {
  /// Only on iPhone, and only in builds whose `env/<flavor>.json` turns it on.
  static NativeAppleAuth? fromEnvironment() =>
      Platform.isIOS && const bool.fromEnvironment('APPLE_SIGN_IN') ? NativeAppleAuth() : null;

  @override
  Future<SocialCredential?> pickAccount() async {
    final random = Random.secure();
    final nonce = base64UrlEncode(List.generate(32, (_) => random.nextInt(256)));
    try {
      final result = await SignInWithApple.getAppleIDCredential(
        scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
        nonce: sha256.convert(utf8.encode(nonce)).toString(),
      );
      final token = result.identityToken;
      if (token == null) throw StateError('Apple returned no identity token');
      return SocialCredential(
        provider: SocialProvider.apple,
        idToken: token,
        // Apple passes the email alongside only the first time; the token always has it.
        email: (result.email ?? emailIn(token) ?? '').toLowerCase(),
        nonce: nonce,
        firstName: _given(result.givenName),
        lastName: _given(result.familyName),
      );
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return null;
      rethrow;
    }
  }

  static String? _given(String? name) => (name ?? '').trim().isEmpty ? null : name!.trim();

  /// The email claim of a token, unverified: for display only.
  static String? emailIn(String token) {
    try {
      final payload = utf8.decode(base64Url.decode(base64Url.normalize(token.split('.')[1])));
      return (jsonDecode(payload) as Map<String, dynamic>)['email'] as String?;
    } on Object {
      return null;
    }
  }
}

final googleAuthProvider = Provider<SocialAuth?>((ref) => NativeGoogleAuth.fromEnvironment());

final appleAuthProvider = Provider<SocialAuth?>((ref) => NativeAppleAuth.fromEnvironment());

/// The ways in this build offers besides email, Apple first as Apple's guidelines expect.
final socialProvidersProvider = Provider<List<SocialProvider>>(
  (ref) => [
    if (ref.watch(appleAuthProvider) != null) SocialProvider.apple,
    if (ref.watch(googleAuthProvider) != null) SocialProvider.google,
  ],
);

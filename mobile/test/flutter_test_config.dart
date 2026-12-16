import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Runs around every test file. The app reads saved choices (the app lock) as it starts, and
/// there is no Keychain in a test, so give it an empty one.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  FlutterSecureStorage.setMockInitialValues({});
  await testMain();
}

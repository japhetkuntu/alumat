import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  test('sessions survive a round trip through storage', () {
    final state = SessionState(
      sessions: [
        session('a'),
        session('b', access: 'b-access'),
      ],
      currentInstitutionId: 'b',
      lastInstitution: institution('b', color: '#0F766E'),
    );

    final restored = decodeSessionState(encodeSessionState(state));

    expect(restored, state);
    expect(restored.current?.tokens.accessToken, 'b-access');
  });

  test('an empty store means signed out', () {
    final restored = decodeSessionState({});
    expect(restored.isSignedIn, isFalse);
    expect(restored.sessions, isEmpty);
  });
}

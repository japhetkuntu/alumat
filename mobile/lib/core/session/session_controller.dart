import 'package:alumunion_app/core/push/device_registration.dart';
import 'package:alumunion_app/core/session/session.dart';
import 'package:alumunion_app/core/storage/session_store.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'session_controller.g.dart';

/// The app's signed-in state: every account it holds a session for, and the one it is showing.
/// Every change is written to secure storage before the state updates.
@Riverpod(keepAlive: true)
class SessionController extends _$SessionController {
  @override
  Future<SessionState> build() => ref.read(sessionStoreProvider).read();

  SessionState get _now => state.value ?? const SessionState();

  /// Adds (or replaces) the session for its institution and shows it.
  Future<void> signedIn(Session session) => _save(
    _now.copyWith(
      sessions: [..._without(session.institution.id), session],
      currentInstitutionId: session.institution.id,
      lastInstitution: session.institution,
    ),
  );

  Future<void> switchTo(String institutionId) async {
    final target = _now.sessions.where((s) => s.institution.id == institutionId).firstOrNull;
    if (target == null) return;
    await _save(
      _now.copyWith(currentInstitutionId: institutionId, lastInstitution: target.institution),
    );
  }

  /// Signs out of the account being shown. Falls back to another saved account, if any.
  /// [remember] keeps the community on the welcome screen for signing back in; a deleted account
  /// is not remembered.
  Future<void> signOutCurrent({bool remember = true}) async {
    final current = _now.current;
    if (current == null) return;
    await ref
        .read(deviceRegistrationProvider)
        .remove(current, othersRemain: _without(current.institution.id).isNotEmpty);
    final remaining = _without(current.institution.id);
    await _save(
      _now.copyWith(
        sessions: remaining,
        currentInstitutionId: remaining.isEmpty ? null : remaining.first.institution.id,
        // So the welcome screen offers password sign-in back into the institution just left.
        lastInstitution: remember ? current.institution : null,
      ),
    );
  }

  /// Called when an account's tokens are refreshed, or with null when they can't be (the session
  /// has ended on the server), which removes that account.
  Future<void> tokensChanged(String institutionId, AuthTokens? tokens) async {
    if (tokens == null) {
      final remaining = _without(institutionId);
      final current = _now.currentInstitutionId == institutionId
          ? (remaining.isEmpty ? null : remaining.first.institution.id)
          : _now.currentInstitutionId;
      await _save(_now.copyWith(sessions: remaining, currentInstitutionId: current));
      return;
    }
    await _save(
      _now.copyWith(
        sessions: _now.sessions
            .map((s) => s.institution.id == institutionId ? s.copyWith(tokens: tokens) : s)
            .toList(),
      ),
    );
  }

  List<Session> _without(String institutionId) =>
      _now.sessions.where((s) => s.institution.id != institutionId).toList();

  Future<void> _save(SessionState next) async {
    await ref.read(sessionStoreProvider).write(next);
    state = AsyncData(next);
  }
}

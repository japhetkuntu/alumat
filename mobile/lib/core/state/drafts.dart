import 'package:alumunion_app/core/session/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Words a member has started typing and not sent yet, by where they were typing them.
///
/// Closing a sheet or leaving a chat for a moment shouldn't cost them what they wrote. Kept in
/// memory only, and dropped when the member switches community or signs out.
final draftsProvider = Provider<Map<String, String>>((ref) {
  ref.watch(sessionControllerProvider.select((s) => s.value?.currentInstitutionId));
  return <String, String>{};
});

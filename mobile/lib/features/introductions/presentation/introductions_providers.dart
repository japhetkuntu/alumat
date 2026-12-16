import 'dart:async';

import 'package:alumunion_app/features/blocks/data/blocks_repository.dart';
import 'package:alumunion_app/features/blocks/presentation/blocks.dart';
import 'package:alumunion_app/features/introductions/data/introductions_repository.dart';
import 'package:alumunion_app/features/introductions/domain/introduction_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'introductions_providers.g.dart';

/// Unread chats and requests waiting, for the badge on the Connections tab. Refreshes itself every
/// 30 seconds while anything shows it, as the web's menu does.
@riverpod
Future<IntroSummary> introSummary(Ref ref) {
  final refresh = Timer(const Duration(seconds: 30), ref.invalidateSelf);
  ref.onDispose(refresh.cancel);
  return ref.watch(introductionsRepositoryProvider).summary();
}

/// Where the member stands with one other member, for the button on their profile.
@riverpod
Future<IntroState> introState(Ref ref, String memberId) =>
    ref.watch(introductionsRepositoryProvider).stateWith(memberId);

/// A list loaded a page at a time.
class IntroList {
  const IntroList({this.items = const [], this.nextCursor, this.loadingMore = false});

  final List<IntroItem> items;
  final String? nextCursor;
  final bool loadingMore;

  bool get hasMore => nextCursor != null;
}

@riverpod
class IntroBoxList extends _$IntroBoxList {
  @override
  Future<IntroList> build(IntroBox box, {String search = ''}) async {
    final page = await ref.watch(introductionsRepositoryProvider).list(box, search: search);
    return IntroList(items: page.items, nextCursor: page.nextCursor);
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || current.loadingMore) return;
    state = AsyncData(
      IntroList(items: current.items, nextCursor: current.nextCursor, loadingMore: true),
    );
    try {
      final page = await ref
          .read(introductionsRepositoryProvider)
          .list(box, cursor: current.nextCursor, search: search);
      state = AsyncData(
        IntroList(items: [...current.items, ...page.items], nextCursor: page.nextCursor),
      );
    } on Object {
      state = AsyncData(current);
      rethrow;
    }
  }
}

/// How the id of a message that didn't send begins. It still begins "local-": the server has never seen it.
const failedPrefix = 'local-failed-';

/// One conversation. New messages are fetched with [poll]; sent ones show at once.
@riverpod
class Conversation extends _$Conversation {
  @override
  Future<IntroDetail> build(String id) => ref.watch(introductionsRepositoryProvider).open(id);

  IntroductionsRepository get _repo => ref.read(introductionsRepositoryProvider);

  /// Messages newer than the last one shown, plus anything about the conversation that changed.
  Future<void> poll() async {
    final current = state.value;
    if (current == null) return;
    final sent = current.messages.where((m) => !m.id.startsWith('local-'));
    final after = sent.isEmpty ? null : sent.last.createdAt;
    final fresh = await _repo.open(id, after: after);
    final latest = state.value ?? current;
    final known = {for (final m in latest.messages) m.id};
    state = AsyncData(
      fresh.copyWith(
        messages: after == null
            // Nothing saved was on screen yet, but something still sending or unsent may be.
            ? [...fresh.messages, ...latest.messages.where((m) => m.id.startsWith('local-'))]
            : [...latest.messages, ...fresh.messages.where((m) => !known.contains(m.id))],
        hasMoreBefore: after == null ? fresh.hasMoreBefore : latest.hasMoreBefore,
      ),
    );
    ref.invalidate(introSummaryProvider);
  }

  /// Older messages, when the member scrolls back.
  Future<void> loadOlder() async {
    final current = state.value;
    if (current == null || current.messages.isEmpty || !current.hasMoreBefore) return;
    final older = await _repo.open(id, before: current.messages.first.createdAt);
    final latest = state.value ?? current;
    final known = {for (final m in latest.messages) m.id};
    state = AsyncData(
      latest.copyWith(
        messages: [...older.messages.where((m) => !known.contains(m.id)), ...latest.messages],
        hasMoreBefore: older.hasMoreBefore,
      ),
    );
  }

  /// Shows the message straight away, then swaps in the saved one. If sending fails the message stays
  /// where it is, marked as not sent, and the error is passed on.
  Future<void> send(String body) async {
    final current = state.value;
    if (current == null) return;
    final local = IntroMessage(
      id: 'local-${DateTime.now().microsecondsSinceEpoch}',
      createdAt: DateTime.now().toUtc(),
      mine: true,
      body: body,
    );
    state = AsyncData(current.copyWith(messages: [...current.messages, local]));
    await _deliver(local);
  }

  /// Tries a message that didn't go once more.
  Future<void> retry(IntroMessage failed) async {
    final current = state.value;
    if (current == null || !current.messages.any((m) => m.id == failed.id)) return;
    final local = failed.copyWith(
      id: 'local-${DateTime.now().microsecondsSinceEpoch}',
      createdAt: DateTime.now().toUtc(),
    );
    state = AsyncData(
      current.copyWith(messages: [...current.messages.where((m) => m.id != failed.id), local]),
    );
    await _deliver(local);
  }

  void discard(IntroMessage failed) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(messages: current.messages.where((m) => m.id != failed.id).toList()),
    );
  }

  Future<void> _deliver(IntroMessage local) async {
    try {
      final saved = await _repo.send(id, local.body);
      final latest = state.value!;
      final arrived = latest.messages.any((m) => m.id == saved.id);
      state = AsyncData(
        latest.copyWith(
          messages: [
            for (final m in latest.messages)
              if (m.id != local.id) m else if (!arrived) saved,
          ],
        ),
      );
    } on Object {
      final latest = state.value!;
      state = AsyncData(
        latest.copyWith(
          messages: [
            for (final m in latest.messages)
              if (m.id == local.id) m.copyWith(id: '$failedPrefix${local.id}') else m,
          ],
        ),
      );
      rethrow;
    }
    ref.invalidate(introBoxListProvider(IntroBox.chats));
  }
}

/// Asking, answering and the menu actions, each followed by the reads they change.
@Riverpod(keepAlive: true)
IntroActions introActions(Ref ref) => IntroActions(ref);

class IntroActions {
  IntroActions(this._ref);

  final Ref _ref;

  IntroductionsRepository get _repo => _ref.read(introductionsRepositoryProvider);

  void _changed({String? id, String? memberId}) {
    _ref
      ..invalidate(introSummaryProvider)
      ..invalidate(introBoxListProvider);
    if (id != null) _ref.invalidate(conversationProvider(id));
    if (memberId != null) _ref.invalidate(introStateProvider(memberId));
  }

  Future<IntroState> ask(String memberId, String reason) async {
    final state = await _repo.ask(memberId, reason);
    _changed(memberId: memberId);
    return state;
  }

  /// Returns the conversation to open after accepting.
  Future<String?> answer(IntroItem item, {required bool accept}) async {
    final target = await _repo.answer(item.id, accept: accept);
    _changed(id: item.id, memberId: item.other.id);
    if (target != null) _ref.invalidate(conversationProvider(target));
    return target;
  }

  Future<void> withdraw(String id, String memberId) async {
    await _repo.withdraw(id);
    _changed(id: id, memberId: memberId);
  }

  Future<void> end(String id, String memberId) async {
    await _repo.end(id);
    _changed(id: id, memberId: memberId);
  }

  Future<void> resume(String id, String memberId) async {
    await _repo.resume(id);
    _changed(id: id, memberId: memberId);
  }

  Future<void> report(String id, String reason, String details) =>
      _repo.report(id, reason, details);

  /// After a block made elsewhere (the shared confirm dialog), so the conversation shows it.
  void blocked(String? id, String memberId) {
    _ref.invalidate(blockedMembersProvider);
    _changed(id: id, memberId: memberId);
  }

  Future<void> unblock(String? id, String memberId) async {
    await _ref.read(blocksRepositoryProvider).unblock(memberId);
    _ref.invalidate(blockedMembersProvider);
    _changed(id: id, memberId: memberId);
  }
}

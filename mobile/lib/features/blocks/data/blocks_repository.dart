import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/blocks/domain/blocked_member.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'blocks_repository.g.dart';

class BlocksRepository {
  const BlocksRepository(this._api);

  final MemberApi _api;

  Future<List<BlockedMember>> list() => _api.get(
    'blocks',
    (d) => [for (final m in (d as List?) ?? const []) BlockedMember.fromJson(asMap(m))],
  );

  Future<void> block(String memberId) => _api.post('blocks', (_) {}, body: {'memberId': memberId});

  Future<void> unblock(String memberId) => _api.delete('blocks/$memberId');
}

@Riverpod(keepAlive: true)
BlocksRepository blocksRepository(Ref ref) => BlocksRepository(ref.watch(memberApiProvider));

import 'package:alumunion_app/core/api/member_api.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reports_repository.g.dart';

/// The reasons a member can give when reporting, in the web's words.
const reportReasons = [
  'Scam or fraud',
  'Harassment or abuse',
  'False or misleading',
  'Inappropriate content',
  'Other',
];

/// Something a member can report: the API's `entityType`, its id and, for most kinds, the title the member saw.
/// For a forum reply the server writes the title itself.
typedef ReportTarget = ({String type, String id, String? title});

class ReportsRepository {
  const ReportsRepository(this._api);

  final MemberApi _api;

  /// Sends the report to the community's admins.
  Future<void> report(ReportTarget target, {required String reason, String? details}) => _api.post(
    'reports',
    (_) {},
    body: {
      'entityType': target.type,
      'entityId': target.id,
      if (target.title != null) 'entityTitle': target.title,
      'reason': reason,
      if (details != null && details.trim().isNotEmpty) 'details': details.trim(),
    },
  );
}

@Riverpod(keepAlive: true)
ReportsRepository reportsRepository(Ref ref) => ReportsRepository(ref.watch(memberApiProvider));

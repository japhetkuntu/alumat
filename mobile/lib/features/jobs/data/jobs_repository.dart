import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/jobs/domain/job_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'jobs_repository.g.dart';

class JobsRepository {
  const JobsRepository(this._api);

  final MemberApi _api;

  /// Open jobs this member may see, newest first. The server leaves out closed ones and those for other year groups.
  Future<Paged<Job>> list(JobQuery query, {int page = 1, int pageSize = 20}) => _api.get(
    'jobs',
    (d) => Paged.fromJson(d, Job.fromJson),
    query: {
      'page': page,
      'pageSize': pageSize,
      'type': query.type,
      'search': query.search.trim(),
      'location': query.location.trim(),
    },
  );

  Future<Job> byId(String id) => _api.get('jobs/$id', (d) => Job.fromJson(asMap(d)));

  /// Sends an opening for an administrator to review. Nobody else sees it until it is approved.
  Future<void> suggest({
    required String title,
    required String company,
    required String type,
    String location = '',
    String? applyUrl,
    DateTime? deadline,
    String? description,
  }) => _api.post(
    'jobs/suggest',
    (_) {},
    body: {
      'title': title.trim(),
      'company': company.trim(),
      'type': type,
      'location': location.trim(),
      if (applyUrl != null && applyUrl.trim().isNotEmpty) 'applyUrl': applyUrl.trim(),
      if (deadline != null)
        'deadline':
            '${deadline.year.toString().padLeft(4, '0')}-${deadline.month.toString().padLeft(2, '0')}-${deadline.day.toString().padLeft(2, '0')}',
      if (description != null && description.trim().isNotEmpty) 'description': description.trim(),
    },
  );
}

@Riverpod(keepAlive: true)
JobsRepository jobsRepository(Ref ref) => JobsRepository(ref.watch(memberApiProvider));

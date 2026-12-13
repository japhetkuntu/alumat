import 'package:alumunion_app/core/state/paged_list.dart';
import 'package:alumunion_app/features/services/data/services_repository.dart';
import 'package:alumunion_app/features/services/domain/service_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'services_providers.g.dart';

@riverpod
class ServiceTypes extends _$ServiceTypes {
  @override
  Future<PagedList<ServiceType>> build() async =>
      PagedList.first(await ref.watch(servicesRepositoryProvider).types());

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(servicesRepositoryProvider).types(page: page),
  );
}

@riverpod
Future<ServiceType> serviceType(Ref ref, String id) =>
    ref.watch(servicesRepositoryProvider).type(id);

/// Every service on offer, by id: a request names its service, and the service's steps and questions turn
/// the request's current step and answers into something readable.
@riverpod
Future<Map<String, ServiceType>> servicesById(Ref ref) async {
  final page = await ref.watch(servicesRepositoryProvider).types(pageSize: 100);
  return {for (final s in page.items) s.id: s};
}

@riverpod
class MyRequests extends _$MyRequests {
  @override
  Future<PagedList<ServiceRequest>> build() async =>
      PagedList.first(await ref.watch(servicesRepositoryProvider).requests());

  Future<void> loadMore() => loadNextPage(
    state.value,
    (s) => state = AsyncData(s),
    (page) => ref.read(servicesRepositoryProvider).requests(page: page),
  );
}

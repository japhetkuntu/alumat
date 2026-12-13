import 'dart:convert';

import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/give/domain/give_models.dart';
import 'package:alumunion_app/features/services/domain/service_models.dart';
import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'services_repository.g.dart';

class ServicesRepository {
  const ServicesRepository(this._api);

  final MemberApi _api;

  Future<Paged<ServiceType>> types({int page = 1, int pageSize = 20, String? search}) => _api.get(
    'services/types',
    (d) => Paged.fromJson(d, ServiceType.fromJson),
    query: {'page': page, 'pageSize': pageSize, 'search': search, 'sortDir': 'desc'},
  );

  Future<ServiceType> type(String id) =>
      _api.get('services/types/$id', (d) => ServiceType.fromJson(asMap(d)));

  Future<Paged<ServiceRequest>> requests({int page = 1, int pageSize = 20}) => _api.get(
    'services/requests',
    (d) => Paged.fromJson(d, ServiceRequest.fromJson),
    query: {'page': page, 'pageSize': pageSize, 'sortDir': 'desc'},
  );

  /// Sends a request and starts paying for it. The server takes a form: the answers as JSON, and each
  /// file as its own part named after its question.
  Future<CheckoutStart> request(
    String serviceTypeId, {
    required Map<String, String> answers,
    required Map<String, String> files,
    required String callbackUrl,
  }) async {
    final form = FormData.fromMap({
      'serviceTypeId': serviceTypeId,
      'answersJson': jsonEncode(answers),
      'callbackUrl': callbackUrl,
    });
    for (final f in files.entries) {
      form.files.add(MapEntry(f.key, await MultipartFile.fromFile(f.value)));
    }
    return await _api.post('services/requests', (d) {
      final m = asMap(d);
      return CheckoutStart(
        reference: m['reference'] as String? ?? '',
        authorizationUrl: m['authorizationUrl'] as String?,
      );
    }, body: form);
  }

  Future<PaymentStatus> status(String reference) =>
      _api.get('services/requests/$reference/status', (d) {
        final m = asMap(d);
        return PaymentStatus(
          reference: m['reference'] as String? ?? reference,
          status: m['paymentStatus'] as String? ?? 'Pending',
          message: m['message'] as String?,
        );
      });
}

@Riverpod(keepAlive: true)
ServicesRepository servicesRepository(Ref ref) => ServicesRepository(ref.watch(memberApiProvider));

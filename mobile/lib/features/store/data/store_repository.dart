import 'dart:convert';

import 'package:alumunion_app/core/api/api_call.dart';
import 'package:alumunion_app/core/api/member_api.dart';
import 'package:alumunion_app/features/give/domain/give_models.dart';
import 'package:alumunion_app/features/store/domain/store_models.dart';
import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'store_repository.g.dart';

/// One line of a checkout: what to buy, and the member's answers to the shop's questions about it.
class CheckoutLine {
  const CheckoutLine({
    required this.productId,
    required this.quantity,
    this.variantId,
    this.answers = const {},
    this.deliveryAnswers = const {},
    this.files = const {},
  });

  final String productId;
  final String? variantId;
  final int quantity;
  final Map<String, String> answers;
  final Map<String, String> deliveryAnswers;

  /// Files to upload, by "details:key" or "delivery:key", as paths on the phone.
  final Map<String, String> files;

  Map<String, Object?> toJson() => {
    'productId': productId,
    'quantity': quantity,
    'variantId': ?variantId,
    if (answers.isNotEmpty) 'answers': answers,
    if (deliveryAnswers.isNotEmpty) 'deliveryAnswers': deliveryAnswers,
  };
}

class StoreRepository {
  const StoreRepository(this._api);

  final MemberApi _api;

  Future<Paged<StoreProduct>> products({int page = 1, int pageSize = 20, String? search}) =>
      _api.get(
        'store/products',
        (d) => Paged.fromJson(d, StoreProduct.fromJson),
        query: {'page': page, 'pageSize': pageSize, 'search': search},
      );

  Future<StoreProduct> product(String id) =>
      _api.get('store/products/$id', (d) => StoreProduct.fromJson(asMap(d)));

  Future<Paged<StoreOrder>> orders({int page = 1, int pageSize = 20}) => _api.get(
    'store/orders',
    (d) => Paged.fromJson(d, StoreOrder.fromJson),
    query: {'page': page, 'pageSize': pageSize, 'sortDir': 'desc'},
  );

  /// Starts paying for [lines]. With files to send, the cart goes as a form, each file named
  /// "{line}:{details|delivery}:{question}" so the server can match it to its question.
  Future<CheckoutStart> checkout(List<CheckoutLine> lines, String callbackUrl) async {
    final body = {
      'items': [for (final l in lines) l.toJson()],
      'callbackUrl': callbackUrl,
    };
    if (lines.every((l) => l.files.isEmpty)) {
      return await _api.post('store/checkout', (d) => CheckoutStart.fromJson(asMap(d)), body: body);
    }
    final form = FormData.fromMap({'cartJson': jsonEncode(body)});
    for (var i = 0; i < lines.length; i++) {
      for (final file in lines[i].files.entries) {
        form.files.add(MapEntry('$i:${file.key}', await MultipartFile.fromFile(file.value)));
      }
    }
    return await _api.post('store/checkout', (d) => CheckoutStart.fromJson(asMap(d)), body: form);
  }

  Future<PaymentStatus> status(String reference) =>
      _api.get('store/orders/$reference/status', (d) => PaymentStatus.fromJson(asMap(d)));
}

@Riverpod(keepAlive: true)
StoreRepository storeRepository(Ref ref) => StoreRepository(ref.watch(memberApiProvider));

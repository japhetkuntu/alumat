import 'package:alumunion_app/core/forms/question.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'store_models.freezed.dart';
part 'store_models.g.dart';

@freezed
abstract class StoreDetail with _$StoreDetail {
  const factory StoreDetail({@Default('') String label, @Default('') String value}) = _StoreDetail;

  factory StoreDetail.fromJson(Map<String, dynamic> json) => _$StoreDetailFromJson(json);
}

/// One way to buy a product, such as size M. Its price already includes any difference from the product's.
@freezed
abstract class StoreVariant with _$StoreVariant {
  const factory StoreVariant({
    required String id,
    @Default(<String, String>{}) Map<String, String> options,
    @Default(0) double price,
    @Default(0) int quantityAvailable,
    String? imageUrl,
  }) = _StoreVariant;

  const StoreVariant._();

  factory StoreVariant.fromJson(Map<String, dynamic> json) => _$StoreVariantFromJson(json);

  /// "M" or "M / Blue", in the product's own order of options when it is given.
  String label([List<String> order = const []]) {
    final keys = order.isEmpty ? options.keys : order.where(options.containsKey);
    return keys.map((k) => options[k]).whereType<String>().where((v) => v.isNotEmpty).join(' / ');
  }
}

@freezed
abstract class StoreProduct with _$StoreProduct {
  const factory StoreProduct({
    required String id,
    required String name,
    @Default('') String description,
    @Default(0) double price,
    @Default(<String>[]) List<String> imageUrls,
    @Default(0) int quantityAvailable,
    String? deliveryInfo,
    @Default(<String>[]) List<String> variantOptionTypes,
    @Default(<StoreVariant>[]) List<StoreVariant> variants,
    String? priceLabel,
    @Default(true) bool trackStock,
    @Default(<StoreDetail>[]) List<StoreDetail> details,
    @Default(<Question>[]) List<Question> fields,
    @Default(<Question>[]) List<Question> deliveryFields,
    @Default(<String>[]) List<String> stages,
  }) = _StoreProduct;

  const StoreProduct._();

  factory StoreProduct.fromJson(Map<String, dynamic> json) => _$StoreProductFromJson(json);

  bool get hasVariants => variantOptionTypes.isNotEmpty;
  bool get asksQuestions => fields.isNotEmpty || deliveryFields.isNotEmpty;
  String? get coverImage => imageUrls.isEmpty ? null : imageUrls.first;

  /// How many can still be bought of [variant] (or of the product, without options). Null when the shop doesn't count.
  int? stockFor(StoreVariant? variant) =>
      trackStock ? (variant?.quantityAvailable ?? quantityAvailable) : null;

  double priceFor(StoreVariant? variant) => variant?.price ?? price;

  /// Nothing left of any option.
  bool get soldOut =>
      trackStock &&
      (hasVariants ? variants.every((v) => v.quantityAvailable <= 0) : quantityAvailable <= 0);

  /// The lowest price among the options, for lists: options can cost more than the product's own price.
  double get fromPrice => hasVariants && variants.isNotEmpty
      ? variants.map((v) => v.price).reduce((a, b) => a < b ? a : b)
      : price;

  bool get pricesVary => hasVariants && variants.map((v) => v.price).toSet().length > 1;

  /// The option matching every choice in [chosen], once each type of option has one.
  StoreVariant? variantFor(Map<String, String> chosen) {
    if (variantOptionTypes.any((t) => chosen[t] == null)) return null;
    for (final v in variants) {
      if (variantOptionTypes.every((t) => v.options[t] == chosen[t])) return v;
    }
    return null;
  }

  /// The values offered for [type], in the order the shop lists its options.
  List<String> valuesFor(String type) => [
    ...{for (final v in variants) ?v.options[type]},
  ];

  /// Whether picking [value] for [type] still leads to something in stock, given the other choices made.
  bool canPick(String type, String value, Map<String, String> chosen) => variants.any(
    (v) =>
        v.options[type] == value &&
        (!trackStock || v.quantityAvailable > 0) &&
        chosen.entries.every((e) => e.key == type || v.options[e.key] == e.value),
  );
}

@freezed
abstract class StoreOrderAnswer with _$StoreOrderAnswer {
  const factory StoreOrderAnswer({
    @Default('Details') String section,
    @Default('') String label,
    @Default('Text') String type,
    @Default('') String value,
  }) = _StoreOrderAnswer;

  factory StoreOrderAnswer.fromJson(Map<String, dynamic> json) => _$StoreOrderAnswerFromJson(json);
}

/// A note from the shop on an item: what changed, and anything they want the member to know.
@freezed
abstract class StoreOrderUpdate with _$StoreOrderUpdate {
  const factory StoreOrderUpdate({
    required DateTime changedAt,
    String? stage,
    String? note,
    String? attachmentUrl,
    String? changedByStaffName,
  }) = _StoreOrderUpdate;

  factory StoreOrderUpdate.fromJson(Map<String, dynamic> json) => _$StoreOrderUpdateFromJson(json);
}

@freezed
abstract class StoreOrderItem with _$StoreOrderItem {
  const factory StoreOrderItem({
    @Default('') String productId,
    @Default('') String productName,
    String? productImageUrl,
    @Default(0) double unitPrice,
    @Default(1) int quantity,
    String? deliveryInfo,
    Map<String, String>? variantOptions,
    @Default(<StoreOrderAnswer>[]) List<StoreOrderAnswer> answers,
    @Default(<String>[]) List<String> stages,
    String? currentStage,
    @Default(<StoreOrderUpdate>[]) List<StoreOrderUpdate> updates,
  }) = _StoreOrderItem;

  const StoreOrderItem._();

  factory StoreOrderItem.fromJson(Map<String, dynamic> json) => _$StoreOrderItemFromJson(json);

  String? get optionLabel {
    final values = (variantOptions ?? const {}).values.where((v) => v.isNotEmpty);
    return values.isEmpty ? null : values.join(' / ');
  }

  int get stageIndex => currentStage == null ? -1 : stages.indexOf(currentStage!);
  bool get finished => stages.isNotEmpty && currentStage == stages.last;
}

@freezed
abstract class StoreDeliveryEvent with _$StoreDeliveryEvent {
  const factory StoreDeliveryEvent({required String status, required DateTime changedAt}) =
      _StoreDeliveryEvent;

  factory StoreDeliveryEvent.fromJson(Map<String, dynamic> json) =>
      _$StoreDeliveryEventFromJson(json);
}

/// Where an order stands, as the member sees it.
enum OrderState { unpaid, failed, inProgress, done, paid }

@freezed
abstract class StoreOrder with _$StoreOrder {
  const factory StoreOrder({
    required String id,
    required DateTime createdAt,
    @Default('') String orderNumber,
    @Default(<StoreOrderItem>[]) List<StoreOrderItem> items,
    @Default(0) double totalAmount,
    @Default('Pending') String status,
    String? transactionRef,
    DateTime? confirmedAt,
    String? deliveryStatus,
    DateTime? deliveryStatusUpdatedAt,
    @Default(<StoreDeliveryEvent>[]) List<StoreDeliveryEvent> deliveryStatusHistory,
  }) = _StoreOrder;

  const StoreOrder._();

  factory StoreOrder.fromJson(Map<String, dynamic> json) => _$StoreOrderFromJson(json);

  int get itemCount => items.fold(0, (n, i) => n + i.quantity);

  OrderState get state {
    switch (status) {
      case 'Pending':
        return OrderState.unpaid;
      case 'Failed':
        return OrderState.failed;
    }
    final staged = items.where((i) => i.stages.isNotEmpty);
    if (staged.isNotEmpty) {
      return staged.every((i) => i.finished) ? OrderState.done : OrderState.inProgress;
    }
    if (deliveryStatus != null && deliveryStatus!.isNotEmpty) {
      return deliveryStatus == 'Delivered' ? OrderState.done : OrderState.inProgress;
    }
    return OrderState.paid;
  }

  /// What the shop is doing with the order now, in a few words, once it is paid.
  String? get progress {
    final staged = items.where((i) => i.stages.isNotEmpty).toList();
    if (staged.length == 1) return staged.single.currentStage;
    if (staged.length > 1) {
      final done = staged.where((i) => i.finished).length;
      return '$done of ${staged.length} items done';
    }
    return deliveryStatus;
  }
}

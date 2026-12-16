import 'package:freezed_annotation/freezed_annotation.dart';

part 'give_models.freezed.dart';
part 'give_models.g.dart';

/// One of the member's payments.
@freezed
abstract class Contribution with _$Contribution {
  const factory Contribution({
    required String id,
    required String campaignId,
    required DateTime createdAt,
    String? campaignTitle,
    @Default(0) double amount,
    @Default('Pending') String status,
    @Default('') String paymentMethod,
    String? transactionRef,
    DateTime? confirmedAt,
  }) = _Contribution;

  const Contribution._();

  factory Contribution.fromJson(Map<String, dynamic> json) => _$ContributionFromJson(json);

  DateTime get date => confirmedAt ?? createdAt;
  bool get isSuccessful => status == 'Successful';
  bool get isPending => status == 'Pending';
  bool get isRejected => status == 'Rejected' || status == 'Failed';

  /// How it was paid, in words: "Card or mobile money", "Bank transfer".
  String get methodLabel => switch (paymentMethod.toLowerCase()) {
    'paystack' || 'online' || 'card' || 'mobilemoney' => 'Paid online',
    'manual' || 'banktransfer' || 'bank' => 'Bank transfer',
    'cash' => 'Cash',
    '' => 'Payment',
    _ => paymentMethod,
  };
}

/// Where to send the member to pay, and the reference to check afterwards.
@freezed
abstract class CheckoutStart with _$CheckoutStart {
  const factory CheckoutStart({required String reference, String? authorizationUrl}) =
      _CheckoutStart;

  factory CheckoutStart.fromJson(Map<String, dynamic> json) => _$CheckoutStartFromJson(json);
}

/// The member's own promise to give to a fundraiser by a date. No money moves when it is made.
class Pledge {
  const Pledge({
    required this.id,
    required this.campaignId,
    required this.amount,
    required this.paid,
    required this.outstanding,
    required this.dueDate,
    required this.state,
  });

  factory Pledge.fromJson(Map<String, dynamic> json) => Pledge(
    id: json['id'] as String,
    campaignId: json['campaignId'] as String,
    amount: (json['amount'] as num).toDouble(),
    paid: (json['paid'] as num? ?? 0).toDouble(),
    outstanding: (json['outstanding'] as num? ?? 0).toDouble(),
    dueDate: DateTime.parse(json['dueDate'] as String),
    state: json['state'] as String? ?? 'Pledged',
  );

  final String id;
  final String campaignId;
  final double amount;
  final double paid;
  final double outstanding;
  final DateTime dueDate;
  final String state;

  bool get isOpen => const {'Pledged', 'PartPaid', 'Overdue'}.contains(state);
}

enum PaymentOutcome { pending, successful, failed }

/// What the server knows about a payment so far.
@freezed
abstract class PaymentStatus with _$PaymentStatus {
  const factory PaymentStatus({
    required String reference,
    @Default('Pending') String status,
    String? message,
  }) = _PaymentStatus;

  const PaymentStatus._();

  factory PaymentStatus.fromJson(Map<String, dynamic> json) => _$PaymentStatusFromJson(json);

  PaymentOutcome get outcome => switch (status.toLowerCase()) {
    'successful' || 'success' || 'confirmed' => PaymentOutcome.successful,
    'pending' || 'unknown' || '' => PaymentOutcome.pending,
    _ => PaymentOutcome.failed,
  };
}

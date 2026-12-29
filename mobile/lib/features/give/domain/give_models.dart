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

    /// Dues only: how it was paid, and what it covers in words ("January to March").
    String? duesPlan,
    String? duesPeriod,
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

enum DuesPlan {
  yearly('Yearly'),
  monthly('Monthly'),
  lifetime('Lifetime');

  DuesPlan(this.value);

  /// Its name on the server.
  final String value;
}

/// A way to pay dues, and for the monthly one how many months.
class DuesChoice {
  const DuesChoice(this.plan, this.months);

  final DuesPlan plan;
  final int months;
}

/// Where the member stands on one year of dues, and every way they can still pay it at their own rate.
class DuesOptions {
  const DuesOptions({
    required this.isLifetime,
    required this.isPaidUp,
    required this.isPaidInFull,
    required this.unpaidMonths,
    required this.monthsDueNow,
    this.year,
    this.paidThrough,
    this.monthlyAmount,
    this.yearAmount,
    this.lifetimeAmount,
    this.isPensionerRate = false,
  });

  factory DuesOptions.fromJson(Map<String, dynamic> json) => DuesOptions(
    year: json['year'] as int?,
    isLifetime: json['isLifetime'] as bool? ?? false,
    isPaidUp: json['isPaidUp'] as bool? ?? false,
    isPaidInFull: json['isPaidInFull'] as bool? ?? false,
    paidThrough: DateTime.tryParse(json['paidThrough'] as String? ?? ''),
    unpaidMonths: [for (final m in json['unpaidMonths'] as List<dynamic>? ?? const []) m as int],
    monthsDueNow: json['monthsDueNow'] as int? ?? 0,
    monthlyAmount: (json['monthlyAmount'] as num?)?.toDouble(),
    yearAmount: (json['yearAmount'] as num?)?.toDouble(),
    lifetimeAmount: (json['lifetimeAmount'] as num?)?.toDouble(),
    isPensionerRate: json['isPensionerRate'] as bool? ?? false,
  );

  final int? year;
  final bool isLifetime;

  /// Nothing is owed right now.
  final bool isPaidUp;

  /// The whole year is covered.
  final bool isPaidInFull;
  final DateTime? paidThrough;

  /// Months (1 to 12) still to pay, oldest first.
  final List<int> unpaidMonths;
  final int monthsDueNow;

  /// Prices are null when that way of paying isn't on offer.
  final double? monthlyAmount;
  final double? yearAmount;
  final double? lifetimeAmount;
  final bool isPensionerRate;

  bool get partOfYear => unpaidMonths.length < 12;

  List<DuesPlan> get plans => [
    if (yearAmount != null) DuesPlan.yearly,
    if (monthlyAmount != null) DuesPlan.monthly,
    if (lifetimeAmount != null) DuesPlan.lifetime,
  ];

  int get startingMonths => monthsDueNow < 1 ? 1 : monthsDueNow;

  /// Someone already paying by month starts on what they owe now, everyone else on the year. With the year paid there is
  /// nothing to start on: lifetime is there if they want it.
  DuesChoice? get startingChoice => isPaidInFull || plans.isEmpty
      ? null
      : monthlyAmount != null && paidThrough != null
      ? DuesChoice(DuesPlan.monthly, startingMonths)
      : DuesChoice(plans.first, startingMonths);

  /// Months that cost as much as settling the year, or more: the server charges the year's price and settles the year.
  bool reachesYear(int months) =>
      yearAmount != null && (monthlyAmount ?? 0) * months >= yearAmount!;

  /// Whether that saves them anything: the last few months at their own price are just those months.
  bool yearIsCheaper(int months) =>
      reachesYear(months) &&
      ((monthlyAmount ?? 0) * months > yearAmount! || months < unpaidMonths.length);

  double amountFor(DuesChoice choice) => switch (choice.plan) {
    DuesPlan.yearly => yearAmount ?? 0,
    DuesPlan.monthly =>
      reachesYear(choice.months) ? yearAmount! : (monthlyAmount ?? 0) * choice.months,
    DuesPlan.lifetime => lifetimeAmount ?? 0,
  };

  /// Where they stand, in a sentence. Null for someone who simply hasn't paid yet.
  String? get standing {
    if (isLifetime) return 'Your dues are paid for life.';
    if (isPaidInFull) return 'Your ${year == null ? '' : '$year '}dues are paid.';
    if (monthlyAmount == null || paidThrough == null) return null;
    return isPaidUp
        ? "You're paid up. Your next payment is for ${monthSpan(unpaidMonths.take(1).toList())}."
        : 'Dues for ${monthSpan(unpaidMonths.take(monthsDueNow).toList())} are due.';
  }

  /// What a choice pays for, in a word or two, for the receipt.
  String covers(DuesChoice choice) => switch (choice.plan) {
    DuesPlan.yearly => partOfYear ? monthSpan(unpaidMonths) : 'Full year',
    DuesPlan.monthly => monthSpan(
      reachesYear(choice.months) ? unpaidMonths : unpaidMonths.take(choice.months).toList(),
    ),
    DuesPlan.lifetime => 'Lifetime',
  };
}

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "March", or "March to May". Months are paid oldest first, so there is never a gap to name.
String monthSpan(List<int> months) => months.isEmpty
    ? ''
    : months.length == 1
    ? _months[months.first - 1]
    : '${_months[months.first - 1]} to ${_months[months.last - 1]}';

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

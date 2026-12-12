import 'package:intl/intl.dart';

/// How the app writes money, dates and times, matching the web portal (`packages/ui/src/lib/utils.ts`).
abstract final class Format {
  static final _money = NumberFormat.currency(locale: 'en_US', symbol: 'GH₵', decimalDigits: 2);
  static final _moneyCompact = NumberFormat.compactCurrency(locale: 'en_US', symbol: 'GH₵');

  /// The exact amount: `GH₵1,250.00`. Use wherever the exact figure matters (a button, a receipt).
  static String money(num amount) => _money.format(amount);

  /// `GH₵50` for a whole amount, `GH₵50.50` otherwise: for amount choices, where the pennies are noise.
  static String moneyWhole(num amount) => amount == amount.roundToDouble()
      ? money(amount).replaceFirst(RegExp(r'\.00$'), '')
      : money(amount);

  /// The exact amount when short enough, else a compact one (`GH₵1.2M`), for small spaces.
  static String moneyFit(num amount, {int maxChars = 12}) {
    final full = money(amount);
    return full.length <= maxChars ? full : _moneyCompact.format(amount);
  }

  /// `Sat 20 Mar 2027`, dropping the year when it is this year.
  static String date(DateTime date, {DateTime? now}) {
    final local = date.toLocal();
    final sameYear = local.year == (now ?? DateTime.now()).year;
    return DateFormat(sameYear ? 'EEE d MMM' : 'EEE d MMM y').format(local);
  }

  /// `9:00 AM`.
  static String time(DateTime date) => DateFormat.jm().format(date.toLocal());

  /// `Sat 20 Mar, 9:00 AM`.
  static String dateTime(DateTime date, {DateTime? now}) =>
      '${Format.date(date, now: now)}, ${time(date)}';

  /// How long ago, in words: `just now`, `5 min ago`, `3 h ago`, `yesterday`, `4 days ago`, else a date.
  static String ago(DateTime date, {DateTime? now}) {
    final diff = (now ?? DateTime.now()).difference(date);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes} min ago';
    if (diff.inDays < 1) return '${diff.inHours} h ago';
    if (diff.inDays == 1) return 'yesterday';
    if (diff.inDays < 7) return '${diff.inDays} days ago';
    return Format.date(date, now: now);
  }
}

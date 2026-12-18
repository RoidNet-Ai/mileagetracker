import 'package:intl/intl.dart';

/// Money and rate text, per currency. A mileage rate is read by drivers as
/// "76 cents a mile" or "55p a mile", not as "0.760 USD", so the table says it
/// the way the authority says it.
class Money {
  Money._();

  static String rate(double rate, String currency) {
    switch (currency) {
      case 'USD':
      case 'CAD':
      case 'AUD':
        return '${_trim(rate * 100)}\u00A2';
      case 'GBP':
        return '${_trim(rate * 100)}p';
      case 'EUR':
        return '${rate.toStringAsFixed(2).replaceAll('.', ',')} \u20AC';
      default:
        return '${_trim(rate)} $currency';
    }
  }

  /// An amount with the currency code, in the reader's own number format.
  static String amount(double value, String currency, String localeCode) {
    final locale = switch (localeCode) {
      'ar' => 'ar',
      'tr' => 'tr',
      'de' => 'de',
      _ => 'en',
    };
    final symbol = switch (currency) {
      'USD' => r'$',
      'CAD' => r'CA$',
      'AUD' => r'A$',
      'GBP' => '\u00A3',
      'EUR' => '\u20AC',
      'TRY' => '\u20BA',
      _ => currency,
    };
    try {
      return NumberFormat.currency(
        locale: locale,
        symbol: symbol,
        decimalDigits: 2,
      ).format(value);
    } catch (_) {
      return '$symbol${value.toStringAsFixed(2)}';
    }
  }

  /// A plain number with the reader's decimal separator.
  static String number(double value, String localeCode, {int digits = 1}) {
    final locale = switch (localeCode) {
      'ar' => 'ar',
      'tr' => 'tr',
      'de' => 'de',
      _ => 'en',
    };
    try {
      return NumberFormat.decimalPatternDigits(
        locale: locale,
        decimalDigits: digits,
      ).format(value);
    } catch (_) {
      return value.toStringAsFixed(digits);
    }
  }

  static String _trim(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    if ((value * 10) == (value * 10).roundToDouble()) {
      return value.toStringAsFixed(1);
    }
    return value.toStringAsFixed(2);
  }
}

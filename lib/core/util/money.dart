import 'package:intl/intl.dart';

import '../l10n/digits.dart';

/// Money and rate text, per currency. A mileage rate is read by drivers as
/// "76 cents a mile" or "55p a mile", not as "0.760 USD", so the table says it
/// the way the authority says it.
class Money {
  Money._();

  /// [localeCode] decides the decimal separator: Turkish and German
  /// write 23,5 with a comma, English and Arabic write 23.5. Digits stay
  /// Latin in every language.
  static String rate(double rate, String currency, {String localeCode = 'en'}) {
    final sep = localeCode == 'tr' || localeCode == 'de' ? ',' : '.';
    switch (currency) {
      case 'USD':
      case 'CAD':
      case 'AUD':
        return '${_trim(rate * 100, sep)}\u00A2';
      case 'GBP':
        return '${_trim(rate * 100, sep)}p';
      case 'EUR':
        return '${rate.toStringAsFixed(2).replaceAll('.', sep)} \u20AC';
      default:
        return '${_trim(rate, sep)} $currency';
    }
  }

  /// An amount, in the reader's own number format, as one unbroken token.
  ///
  /// The symbol and the digits are wrapped in a left-to-right isolate, so an
  /// amount inside Arabic text renders as `$150.04` in that order rather than
  /// being reordered by the paragraph direction and split by a gap. Digits stay
  /// Latin in every language, which is what the owner asked for.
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
    String digits;
    try {
      // latinDigits: the rule is Latin digits in every language, and a locale
      // may format with Arabic-Indic ones without asking.
      digits = latinDigits(NumberFormat.decimalPatternDigits(
        locale: locale,
        decimalDigits: 2,
      ).format(value));
    } catch (_) {
      digits = value.toStringAsFixed(2);
    }
    // Turkish and German put the symbol after the number; English and Arabic
    // put it before, with no space either way.
    final symbolAfter = locale == 'tr' || locale == 'de';
    final text = symbolAfter ? '$digits\u00A0$symbol' : '$symbol$digits';
    return '\u2066$text\u2069';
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
      // Latin digits in every language, Arabic included: see digits.dart.
      return latinDigits(NumberFormat.decimalPatternDigits(
        locale: locale,
        decimalDigits: digits,
      ).format(value));
    } catch (_) {
      return value.toStringAsFixed(digits);
    }
  }

  static String _trim(double value, [String sep = '.']) {
    // 0.55 * 100 is 55.00000000000001, which printed as "55.00p". Round the
    // floating point noise away before deciding how many decimals to show.
    final v = double.parse(value.toStringAsFixed(2));
    if (v == v.roundToDouble()) return v.toStringAsFixed(0);
    if ((v * 10) == (v * 10).roundToDouble()) {
      return v.toStringAsFixed(1).replaceAll('.', sep);
    }
    return v.toStringAsFixed(2).replaceAll('.', sep);
  }
}

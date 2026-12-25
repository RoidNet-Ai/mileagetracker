import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// The only place a date, a time or a number becomes text.
///
/// The owner rule is Latin digits (0-9) in every language, with only the
/// currency symbol and the month name localized. Two things make that harder
/// than it reads: intl hands an Arabic month name AND Arabic-Indic digits
/// together, so formatting with the language and formatting with Latin digits
/// are not the same call; and MaterialLocalizations formats a time before any
/// code of ours sees the string, so wrapping our own formatters is not enough.
///
/// So: format here, and normalize the digits of whatever comes back.
///
/// A DateFormat, NumberFormat or MaterialLocalizations.formatX call anywhere
/// else in lib/ is red. roidnet-workflows runs that gate on every push, against
/// a per-repo allowlist that only shrinks - so this file is the way to format,
/// not a suggestion. A unit test that formats a date outside a widget tree has
/// to call initializeDateFormatting first, the way MaterialApp does for the app.

/// Latin digits in every language: U+0660-0669 and U+06F0-06F9 to 0-9.
String latinDigits(String text) => text.replaceAllMapped(
      RegExp(r'[\u0660-\u0669\u06F0-\u06F9]'),
      (m) {
        final c = m[0]!.codeUnitAt(0);
        return '${c >= 0x6F0 ? c - 0x6F0 : c - 0x660}';
      },
    );

/// The locale a number formatter may take: never Arabic, because its digits are
/// the thing being kept out. Other locales keep their own separators.
String _numberLocale(String languageCode) =>
    languageCode == 'ar' ? 'en' : languageCode;

/// A date with a localized month name and Latin digits, e.g. 23 ديسمبر 2026.
String formatDate(DateTime date, String languageCode,
        {String pattern = 'd MMM y'}) =>
    latinDigits(DateFormat(pattern, languageCode).format(date));

/// A date and a time, both normalized.
String formatDateTime(DateTime date, String languageCode,
        {String pattern = 'd MMM y', String timePattern = 'HH:mm'}) =>
    latinDigits(DateFormat('$pattern $timePattern', languageCode).format(date));

/// A time the way Material draws it - which is where Arabic-Indic digits
/// otherwise arrive from outside this app's code.
String formatTime(BuildContext context, TimeOfDay time, String languageCode) {
  final localizations = MaterialLocalizations.of(context);
  final always24 = MediaQuery.alwaysUse24HourFormatOf(context);
  return latinDigits(
      localizations.formatTimeOfDay(time, alwaysUse24HourFormat: always24));
}

/// A count or a measurement. Latin digits in every language.
String formatNumber(num value, String languageCode,
        {String pattern = '#,##0.##'}) =>
    NumberFormat(pattern, _numberLocale(languageCode)).format(value);

/// An amount with its symbol: the number in Latin digits, the symbol localized.
String formatMoney(num value, String languageCode, String symbol,
    {int decimals = 2}) {
  final number = NumberFormat(
          decimals == 0 ? '#,##0' : '#,##0.${'0' * decimals}',
          _numberLocale(languageCode))
      .format(value);
  return languageCode == 'ar' ? '$number\u00A0$symbol' : '$symbol$number';
}

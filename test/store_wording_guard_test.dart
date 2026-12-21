import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/core/l10n/strings.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:mileagetracker/rates/sources.dart';

/// Store images must never show price, discount or free wording, in the
/// caption or inside the captured screen (Apple Guideline 2.3.7). The Arabic
/// tab once read «الأسعار» and the claimable label «قابل للخصم», so nearly
/// every Arabic screenshot carried forbidden words; the English sources
/// screen said "fuel prices" and "priced". Rates are called rates in every
/// language now, and this guard keeps it that way.
///
/// Official document titles and URLs in the sources list are attribution
/// (IRS, GOV.UK and the rest) and are not scanned; the sentence the app
/// itself writes about each document is.
void main() {
  final forbidden = <String, RegExp>{
    'en': RegExp(r'\b(price|prices|priced|discount|free|sale)\b',
        caseSensitive: false),
    'ar': RegExp(r'سعر|أسعار|خصم|مجاني'),
    'tr': RegExp(r'fiyat|ücretsiz|indirim|indirilebilir|ucuz',
        caseSensitive: false),
    'de': RegExp(r'preis|rabatt|kostenlos|günstiger', caseSensitive: false),
  };

  test('no price, discount or free wording in any UI string', () {
    for (final entry in Strings.table.entries) {
      final pattern = forbidden[entry.key]!;
      for (final item in entry.value.entries) {
        expect(pattern.hasMatch(item.value), isFalse,
            reason: '${entry.key}.${item.key}: ${item.value}');
      }
    }
  });

  test('no forbidden wording in the sentences the app writes about sources',
      () {
    final pattern = forbidden['en']!;
    for (final source in allSources) {
      expect(pattern.hasMatch(source.establishes), isFalse,
          reason: '${source.id}: ${source.establishes}');
    }
  });

  test('Arabic rates tab and claimable label use rate and tax wording', () {
    final ar = Strings('ar');
    expect(ar.t('tabRates'), 'المعدلات');
    expect(ar.t('claimable'), 'يُحسب للضريبة');
    expect(ar.t('totalClaimable'), 'يُحسب للضريبة');
  });

  test('miles are the default unit for the US and UK, km elsewhere', () {
    expect(countryReadsMiles('US'), isTrue);
    expect(countryReadsMiles('GB'), isTrue);
    for (final code in ['CA', 'AU', 'DE', 'TR']) {
      expect(countryReadsMiles(code), isFalse, reason: code);
    }
    // A fresh install starts on the US with the unit following the country,
    // so an en-US phone reads miles, never kilometres.
    const settings = AppSettings();
    expect(settings.defaultCountry, 'US');
    expect(settings.unitMode, 'auto');
  });
}

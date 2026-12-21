import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mileagetracker/core/l10n/strings.dart';
import 'package:mileagetracker/core/util/money.dart';
import 'package:mileagetracker/ui/rates_page.dart';

/// Locale wording guards from the store-image review (musa #28): Turkish
/// charity read «Hayır» (which means "no"), the flat rate read «76¢ Her mil»
/// and «76¢ Je Meile», Turkish/German decimals used a dot, and the Sources
/// screen printed its title twice with raw truncated URLs.
void main() {
  test('Turkish charity is Bağış, never Hayır', () {
    final tr = Strings('tr');
    expect(tr.t('purposeCharity'), 'Bağış');
    expect(tr.t('noteUsCharity'), startsWith('Bağış oranı'));
    for (final value in Strings.table['tr']!.values) {
      expect(value.contains('Hayır oranı'), isFalse, reason: value);
    }
  });

  test('flat rate phrase reads naturally in every language', () {
    expect(
      Strings('tr').t('flat', {'unit': Strings('tr').t('flatUnitMile')}),
      'mil başına',
    );
    expect(
      Strings('de').t('flat', {'unit': Strings('de').t('flatUnitMile')}),
      'je Meile',
    );
    expect(
      Strings('en').t('flat', {'unit': Strings('en').t('flatUnitMile')}),
      'per mile',
    );
    expect(Strings('de').t('purposeCharity'), 'Gemeinnützig');
  });

  test('rate decimals use a comma in Turkish and German, Latin digits', () {
    expect(Money.rate(0.235, 'USD', localeCode: 'tr'), '23,5¢');
    expect(Money.rate(0.235, 'USD', localeCode: 'de'), '23,5¢');
    expect(Money.rate(0.235, 'USD', localeCode: 'en'), '23.5¢');
    expect(Money.rate(0.235, 'USD', localeCode: 'ar'), '23.5¢');
    expect(Money.rate(0.76, 'USD', localeCode: 'tr'), '76¢');
    expect(Money.rate(0.38, 'EUR', localeCode: 'de'), '0,38 €');
    expect(Money.rate(0.38, 'EUR', localeCode: 'en'), '0.38 €');
    expect(Money.rate(0.55, 'GBP', localeCode: 'de'), '55p');
    for (final code in Strings.supported) {
      final text = Money.rate(0.235, 'USD', localeCode: code);
      expect(RegExp(r'[٠-٩]').hasMatch(text), isFalse, reason: text);
    }
  });

  test('source links display clean, without scheme', () {
    expect(
      SourceTile.displayUrl('https://www.irs.gov/tax-professionals/rates'),
      'irs.gov/tax-professionals/rates',
    );
    expect(
      SourceTile.displayUrl('https://cdn.gib.gov.tr/api/file?objectKey=a%2Fb'),
      'cdn.gib.gov.tr/api/file?objectKey=a/b',
    );
  });

  for (final code in Strings.supported) {
    testWidgets('Sources title appears once in $code', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(code),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [
            Locale('en'),
            Locale('ar'),
            Locale('tr'),
            Locale('de'),
          ],
          home: const SourcesPage(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(Strings(code).t('sourcesTitle')), findsOneWidget);
    });
  }
}

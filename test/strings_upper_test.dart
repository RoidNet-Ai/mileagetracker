import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/core/l10n/strings.dart';

void main() {
  test('Turkish capitals keep both i letters', () {
    final s = Strings('tr');
    expect(s.upper('Tarih'), 'TARİH');
    expect(s.upper('Müşteriye göre'), 'MÜŞTERİYE GÖRE');
    expect(s.upper('Geliyor'), 'GELİYOR');
    expect(s.upper('İş'), 'İŞ');
    expect(s.upper('Işık'), 'IŞIK');
  });

  test('the other languages capitalise as before', () {
    expect(Strings('de').upper('Fahrtenbuch'), 'FAHRTENBUCH');
    expect(Strings('en').upper('Trips'), 'TRIPS');
    expect(Strings('ar').upper('الرحلات'), 'الرحلات');
  });

  test('the flat rate sentence takes a singular unit', () {
    final de = Strings('de');
    final en = Strings('en');
    expect(de.t('flat', {'unit': de.t('flatUnitMile')}), 'Je Meile');
    expect(de.t('flat', {'unit': de.t('flatUnitKm')}), 'Je Kilometer');
    expect(en.t('flat', {'unit': en.t('flatUnitMile')}), 'Every mile');
  });
}

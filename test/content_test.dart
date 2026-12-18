import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/core/l10n/digits.dart';
import 'package:mileagetracker/rates/rate_data.dart';
import 'package:mileagetracker/rates/sources.dart';

void main() {
  test('every rate period points at a source that exists', () {
    for (final country in allCountries) {
      for (final period in country.periods) {
        expect(
          allSources.any((s) => s.id == period.sourceId),
          isTrue,
          reason: '${country.code} ${period.id} has no source',
        );
      }
      for (final note in country.notes) {
        expect(
          allSources.any((s) => s.id == note.sourceId),
          isTrue,
          reason: '${country.code} note ${note.key} has no source',
        );
      }
    }
  });

  test('every country has a published authority address', () {
    for (final country in allCountries) {
      expect(country.authorityUrl.startsWith('https://'), isTrue);
      expect(country.authority.trim(), isNotEmpty);
      expect(country.hasPerUnitRate || country.caps.isNotEmpty, isTrue);
    }
  });

  test('a country with no per-kilometre rate ships no invented rate', () {
    for (final country in allCountries.where((c) => !c.hasPerUnitRate)) {
      expect(country.periods, isEmpty);
    }
  });

  test('no source is cited by nothing', () {
    final cited = <String>{
      for (final c in allCountries) ...c.periods.map((p) => p.sourceId),
      for (final c in allCountries) ...c.notes.map((n) => n.sourceId),
    };
    for (final s in allSources) {
      expect(cited.contains(s.id), isTrue, reason: '${s.id} is never cited');
      expect(s.retrievedOn, isNotEmpty);
      expect(s.docRef, isNotEmpty);
      expect(s.url.startsWith('https://'), isTrue);
    }
  });

  test('Arabic-Indic digits are rewritten to Latin', () {
    final arabicIndic = String.fromCharCodes(List.generate(10, (i) => 0x0660 + i));
    for (var i = 0; i < 10; i++) {
      expect(latinDigits('x${arabicIndic[i]}y'), 'x${i}y');
    }
  });
}

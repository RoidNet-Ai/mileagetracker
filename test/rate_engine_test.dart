import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/rates/rate_data.dart';
import 'package:mileagetracker/rates/rate_engine.dart';

void main() {
  const engine = RateEngine();
  final us = countryByCode('US');
  final gb = countryByCode('GB');
  final ca = countryByCode('CA');
  final au = countryByCode('AU');
  final de = countryByCode('DE');
  final tr = countryByCode('TR');

  RateQuote us100(DateTime date, {Purpose purpose = Purpose.business}) =>
      engine.quote(
        country: us,
        date: date,
        purpose: purpose,
        distanceKm: 160.9344,
      );

  test('the US rate changes inside 2026, on 1 July', () {
    expect(us100(DateTime(2026, 6, 30)).amount, 72.50);
    expect(us100(DateTime(2026, 7, 1)).amount, 76.00);
    expect(us100(DateTime(2026, 3, 1)).amount, 72.50);
    expect(us100(DateTime(2026, 12, 31)).amount, 76.00);
  });

  test('the US charity rate stays at 14 cents through the change', () {
    expect(us100(DateTime(2026, 2, 1), purpose: Purpose.charity).amount, 14.00);
    expect(us100(DateTime(2026, 9, 1), purpose: Purpose.charity).amount, 14.00);
  });

  test('a 2026 trip before the UK rise uses 45p, after it uses 55p', () {
    expect(
      engine
          .quote(
            country: gb,
            date: DateTime(2026, 4, 5),
            purpose: Purpose.business,
            distanceKm: 160.9344,
          )
          .amount,
      45.00,
    );
    expect(
      engine
          .quote(
            country: gb,
            date: DateTime(2026, 4, 6),
            purpose: Purpose.business,
            distanceKm: 160.9344,
          )
          .amount,
      55.00,
    );
  });

  test('the UK 10,000-mile threshold splits a trip across two rates', () {
    final q = engine.quote(
      country: gb,
      date: DateTime(2026, 5, 1),
      purpose: Purpose.business,
      distanceKm: RateEngine.fromUnit(20, RateUnit.mile),
      priorDistanceInUnit: 9990,
    );
    expect(q.parts.length, 2);
    expect(q.parts.first.distance, closeTo(10, 0.0001));
    expect(q.parts.first.rate, 0.55);
    expect(q.parts.last.rate, 0.25);
    expect(q.amount, 8.00);
  });

  test('the UK tax year starts on 6 April, so the threshold resets then', () {
    expect(gb.taxYearStart(DateTime(2026, 4, 5)), DateTime(2025, 4, 6));
    expect(gb.taxYearStart(DateTime(2026, 4, 6)), DateTime(2026, 4, 6));
  });

  test('Canada splits at 5,000 km and rises to 73 cents in 2026', () {
    final q = engine.quote(
      country: ca,
      date: DateTime(2026, 8, 1),
      purpose: Purpose.business,
      distanceKm: 20,
      priorDistanceInUnit: 4990,
    );
    expect(q.parts.first.rate, 0.73);
    expect(q.parts.last.rate, 0.67);
    expect(q.amount, 14.00);

    final y2025 = engine.quote(
      country: ca,
      date: DateTime(2025, 8, 1),
      purpose: Purpose.business,
      distanceKm: 10,
    );
    expect(y2025.amount, 7.20);
  });

  test('Australia stops at 5,000 km and says so', () {
    final over = engine.quote(
      country: au,
      date: DateTime(2026, 8, 1),
      purpose: Purpose.business,
      distanceKm: 20,
      priorDistanceInUnit: 4990,
    );
    expect(over.amount, 9.10);
    expect(over.reasonKey, QuoteReason.capReached);

    final past = engine.quote(
      country: au,
      date: DateTime(2026, 8, 1),
      purpose: Purpose.business,
      distanceKm: 20,
      priorDistanceInUnit: 5000,
    );
    expect(past.amount, 0);
    expect(past.reasonKey, QuoteReason.capReached);

    final lastYear = engine.quote(
      country: au,
      date: DateTime(2026, 5, 1),
      purpose: Purpose.business,
      distanceKm: 10,
    );
    expect(lastYear.amount, 8.80);
  });

  test('Germany is flat 38 cents for a commute in 2026 and split in 2025', () {
    final now = engine.quote(
      country: de,
      date: DateTime(2026, 5, 4),
      purpose: Purpose.commute,
      distanceKm: 30,
    );
    expect(now.parts.length, 1);
    expect(now.amount, 11.40);

    final before = engine.quote(
      country: de,
      date: DateTime(2025, 5, 4),
      purpose: Purpose.commute,
      distanceKm: 30,
    );
    expect(before.parts.length, 2);
    expect(before.amount, 9.80);

    final trip = engine.quote(
      country: de,
      date: DateTime(2026, 5, 4),
      purpose: Purpose.business,
      distanceKm: 100,
    );
    expect(trip.amount, 30.00);
  });

  test('Turkey publishes no per-kilometre rate and the app says that', () {
    final q = engine.quote(
      country: tr,
      date: DateTime(2026, 5, 4),
      purpose: Purpose.business,
      distanceKm: 100,
    );
    expect(q.claimable, false);
    expect(q.amount, 0);
    expect(q.reasonKey, QuoteReason.noPerUnitRate);
  });

  test('a personal trip is never claimable', () {
    final q = engine.quote(
      country: us,
      date: DateTime(2026, 8, 1),
      purpose: Purpose.personal,
      distanceKm: 100,
    );
    expect(q.claimable, false);
    expect(q.reasonKey, QuoteReason.personal);
  });

  test('a date with no published period returns no rate, not a guess', () {
    final q = engine.quote(
      country: us,
      date: DateTime(2024, 6, 1),
      purpose: Purpose.business,
      distanceKm: 100,
    );
    expect(q.claimable, false);
    expect(q.reasonKey, QuoteReason.noRateForDate);
  });

  test('the UK has no medical rate, and that is not an error', () {
    final q = engine.quote(
      country: gb,
      date: DateTime(2026, 5, 1),
      purpose: Purpose.medical,
      distanceKm: 100,
    );
    expect(q.claimable, false);
    expect(q.reasonKey, QuoteReason.noRateForPurpose);
  });

  test('one kilometre converts to miles exactly once', () {
    expect(RateEngine.toUnit(1609.344, RateUnit.mile), closeTo(1000, 0.0001));
    expect(RateEngine.fromUnit(100, RateUnit.mile), closeTo(160.9344, 0.0001));
  });
}

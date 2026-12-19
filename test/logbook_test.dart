import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:mileagetracker/rates/rate_data.dart';
import 'package:mileagetracker/rates/rate_engine.dart';
import 'package:mileagetracker/report/export.dart';
import 'package:mileagetracker/report/logbook.dart';

/// The ATO logbook asks for the destination and the reason of every work
/// journey, and the CRA asks for the odometer at the two ends of the fiscal
/// period. Both are rules with a published source, so both are tested here
/// rather than trusted to the screen that happens to draw them.
Trip trip({
  String id = 't1',
  String vehicleId = 'v1',
  String countryCode = 'AU',
  Purpose purpose = Purpose.business,
  String destination = 'Customer depot',
  String reason = 'Delivered the order',
  double? startOdometer = 1000,
  double? endOdometer = 1042,
  double distance = 0,
  DateTime? startAt,
}) =>
    Trip(
      id: id,
      vehicleId: vehicleId,
      purpose: purpose,
      categoryId: 'otherbusiness',
      countryCode: countryCode,
      startAt: startAt ?? DateTime(2026, 8, 3, 9),
      endAt: DateTime(2026, 8, 3, 10),
      startOdometer: startOdometer,
      endOdometer: endOdometer,
      distance: distance,
      toAddress: destination,
      note: reason,
    );

void main() {
  group('ATO logbook', () {
    test('a complete work journey has no gaps', () {
      expect(AtoLogbook.gaps(trip()), isEmpty);
      expect(AtoLogbook.isComplete(trip()), isTrue);
    });

    test('a journey without a destination or a reason is incomplete', () {
      expect(AtoLogbook.gaps(trip(destination: '  ')), ['destination']);
      expect(AtoLogbook.gaps(trip(reason: '')), ['reason']);
      expect(
        AtoLogbook.gaps(trip(destination: '', reason: '')),
        ['destination', 'reason'],
      );
    });

    test('a journey without the odometer pair is incomplete', () {
      expect(
        AtoLogbook.gaps(trip(startOdometer: null, endOdometer: null, distance: 42)),
        ['odometerStart', 'odometerEnd'],
      );
    });

    test('a personal journey is not itemised by the logbook', () {
      expect(AtoLogbook.gaps(trip(purpose: Purpose.personal, destination: '')), isEmpty);
    });

    test('another country does not borrow the Australian requirement', () {
      expect(AtoLogbook.gaps(trip(countryCode: 'US', destination: '')), isEmpty);
    });
  });

  group('period record', () {
    test('the meter sets the total and the work journeys set the share', () {
      final trips = [
        trip(id: 'a', startOdometer: 1000, endOdometer: 1100),
        trip(id: 'b', purpose: Purpose.personal, startOdometer: 1100, endOdometer: 1500),
      ];
      final use = periodUse(
        trips: trips,
        countryCode: 'AU',
        reading: PeriodReading(
          id: 'p1',
          vehicleId: 'v1',
          start: DateTime(2026, 7, 1),
          startOdometer: 900,
          end: DateTime(2027, 6, 30),
          endOdometer: 1900,
        ),
      );
      expect(use.fromMeter, isTrue);
      expect(use.totalKm, 1000);
      expect(use.workKm, 100);
      expect(use.businessUsePct, closeTo(10, 0.001));
      expect(use.journeys, 1);
      expect(use.incompleteJourneys, 0);
    });

    test('without the meter the total falls back to the trips and says so', () {
      final use = periodUse(
        trips: [trip(id: 'a', startOdometer: 1000, endOdometer: 1100)],
        countryCode: 'AU',
      );
      expect(use.fromMeter, isFalse);
      expect(use.totalKm, 100);
    });

    test('incomplete journeys are counted, not hidden', () {
      final use = periodUse(
        trips: [trip(destination: '', reason: '')],
        countryCode: 'AU',
      );
      expect(use.incompleteJourneys, 1);
    });
  });

  group('period reading vehicles', () {
    const vehicles = [
      Vehicle(id: 'ca', name: 'Canadian van', countryCode: 'CA'),
      Vehicle(id: 'au', name: 'Australian ute', countryCode: 'AU'),
      Vehicle(id: 'us', name: 'US pickup', countryCode: 'US'),
    ];

    test('a Canadian vehicle is offered the readings with no trips at all', () {
      final ids = periodReadingVehicles(
        vehicles: vehicles,
        trips: const [],
        countries: const {'CA', 'AU'},
      ).map((v) => v.id);
      expect(ids, containsAll(['ca', 'au']));
      expect(ids, isNot(contains('us')));
    });

    test('a trip in Canada pulls in a vehicle registered elsewhere', () {
      final ids = periodReadingVehicles(
        vehicles: vehicles,
        trips: [trip(vehicleId: 'us', countryCode: 'CA')],
        countries: const {'CA', 'AU'},
      ).map((v) => v.id);
      expect(ids, contains('us'));
    });
  });

  group('Australian rate table', () {
    final au = countryByCode('AU');

    test('pays for work-related kilometres only', () {
      final period = au.periodFor(DateTime(2026, 8, 1))!;
      expect(period.rates.keys, [Purpose.business]);
      expect(period.rates[Purpose.medical], isNull);
      expect(period.rates[Purpose.moving], isNull);
    });

    test('carries the rate the ATO publishes for the income year', () {
      expect(au.periodFor(DateTime(2026, 8, 1))!.rates[Purpose.business]!.first.rate, 0.91);
      expect(au.periodFor(DateTime(2026, 6, 30))!.rates[Purpose.business]!.first.rate, 0.88);
    });
  });

  group('the exported spreadsheet', () {
    late Directory dir;
    late AppController controller;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('mileage_logbook');
      final store = await AppStore.open(dir);
      await store.replace(AppData(
        trips: [
          trip(id: 'au1', vehicleId: 'au'),
          trip(
            id: 'au2',
            vehicleId: 'au',
            destination: '',
            reason: '',
            startOdometer: null,
            endOdometer: null,
            distance: 30,
          ),
        ],
        vehicles: const [
          Vehicle(id: 'au', name: 'Ute', countryCode: 'AU'),
          Vehicle(id: 'ca', name: 'Van', countryCode: 'CA'),
        ],
        categories: Category.defaults,
        settings: const AppSettings(defaultVehicleId: 'au'),
      ));
      controller = AppController(store);
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('carries the destination, the reason and the odometer pair', () {
      final rows = ReportBuilder(controller).csvRows(
        trips: controller.trips,
        from: DateTime(2026, 7, 1),
        to: DateTime(2026, 6, 30, 23, 59),
      );
      final header = rows.first;
      expect(header, contains('Destination'));
      expect(header, contains('Reason'));
      expect(header, contains('Odometer start'));
      final first = rows[1];
      expect(first[header.indexOf('Destination')], 'Customer depot');
      expect(first[header.indexOf('Reason')], 'Delivered the order');
      expect(first[header.indexOf('Odometer start')], '1000');
      expect(first[header.indexOf('Odometer end')], '1042');
    });

    test('carries a period block for every vehicle the rules cover', () {
      final rows = ReportBuilder(controller).csvRows(
        trips: controller.trips,
        from: DateTime(2026, 7, 1),
        to: DateTime(2027, 6, 30),
      );
      final flat = rows.map((r) => r.join('|')).join('\n');
      expect(flat, contains('Period record|Ute'));
      // The Canadian vehicle has no trip and still gets its block, with the
      // readings named as not recorded rather than silently left out.
      expect(flat, contains('Period record|Van'));
      expect(flat, contains('not recorded'));
      // The Australian block carries the logbook counts.
      expect(flat, contains('Logbook journeys|2'));
      expect(flat, contains('Logbook journeys missing a detail|1'));
    });
  });

  group('the unit a reading was typed in', () {
    Trip usTrip({double? distance, double? startOdo, double? endOdo}) => Trip(
          id: 'us1',
          vehicleId: 'v1',
          purpose: Purpose.business,
          categoryId: 'sales',
          countryCode: 'US',
          startAt: DateTime(2026, 8, 3, 9),
          endAt: DateTime(2026, 8, 3, 10),
          distance: distance,
          startOdometer: startOdo,
          endOdometer: endOdo,
          unit: unitMiles,
        );

    test('100 miles is kept as typed and priced as 160.934 km', () {
      final t = usTrip(distance: 100);
      // The record is the number that was typed, in the unit it was typed in.
      expect(t.distance, 100);
      expect(t.unit, unitMiles);
      expect(t.effectiveDistance, 100);
      // The arithmetic is in kilometres: 100 miles is 160.9344 km.
      expect(t.effectiveKm, closeTo(160.9344, 0.0001));

      final quote = const RateEngine().quote(
        country: countryByCode('US'),
        date: t.startAt,
        purpose: Purpose.business,
        distanceKm: t.effectiveKm,
      );
      // The US pays 76 cents a mile from 1 July 2026, so 100 miles is $76.00.
      expect(quote.amount, closeTo(76.00, 0.01));
      expect(quote.currency, 'USD');
    });

    test('an odometer pair typed in miles converts once, not twice', () {
      final t = usTrip(startOdo: 25600, endOdo: 25700);
      expect(t.effectiveDistance, 100);
      expect(t.effectiveKm, closeTo(160.9344, 0.0001));
      expect(t.startOdometerKm, closeTo(25600 * kmPerMile, 0.001));
    });

    test('a kilometre trip is untouched by the conversion', () {
      final t = Trip(
        id: 'au1',
        vehicleId: 'v1',
        purpose: Purpose.business,
        categoryId: 'delivery',
        countryCode: 'AU',
        startAt: DateTime(2026, 8, 3, 9),
        distance: 100,
      );
      expect(t.unit, unitKm);
      expect(t.effectiveKm, 100);
    });

    test('a range of miles adds up in miles, a mixed range in kilometres',
        () async {
      final miles = [usTrip(distance: 100), usTrip(distance: 50)];
      final mixed = [
        usTrip(distance: 100),
        trip(distance: 160.9344, startOdometer: null, endOdometer: null),
      ];
      final dir = await Directory.systemTemp.createTemp('mileage_units');
      final c = AppController(await AppStore.open(dir));
      expect(c.rangeDistance(miles).value, 150);
      expect(c.rangeDistance(miles).miles, isTrue);
      expect(c.rangeDistance(mixed).miles, isFalse);
      expect(c.rangeDistance(mixed).value, closeTo(160.9344 + 160.9344, 0.001));
    });

    test('the spreadsheet prints the typed number with its unit', () async {
      final dir = await Directory.systemTemp.createTemp('mileage_units_csv');
      final c = AppController(await AppStore.open(dir));
      final rows = ReportBuilder(c).csvRows(
        trips: [usTrip(distance: 100)],
        from: DateTime(2026, 8, 1),
        to: DateTime(2026, 8, 31),
      );
      final header = rows.first;
      final row = rows[1];
      expect(row[header.indexOf('Distance')], '100.0');
      expect(row[header.indexOf('Unit')], 'mi');
      expect(row[header.indexOf('Distance (km)')], '160.9');
    });
  });

  group('a journey outside its period', () {
    final reading = PeriodReading(
      id: 'p1',
      vehicleId: 'v1',
      start: DateTime(2026, 7, 1),
      startOdometer: 88410,
      end: DateTime(2026, 9, 30),
      endOdometer: 92160,
    );

    test('a journey inside the dates and the meter is inside', () {
      final t = Trip(
        id: 'a',
        vehicleId: 'v1',
        purpose: Purpose.business,
        categoryId: 'delivery',
        countryCode: 'AU',
        startAt: DateTime(2026, 8, 3),
        startOdometer: 88600,
        endOdometer: 88650,
      );
      expect(journeyOutsidePeriod(t, reading), isFalse);
    });

    test('a journey dated outside the period is flagged', () {
      final t = Trip(
        id: 'b',
        vehicleId: 'v1',
        purpose: Purpose.business,
        categoryId: 'delivery',
        countryCode: 'AU',
        startAt: DateTime(2026, 12, 14),
        startOdometer: 88600,
        endOdometer: 88650,
      );
      expect(journeyOutsidePeriod(t, reading), isTrue);
    });

    test('a journey whose meter reading is outside the period is flagged', () {
      final t = Trip(
        id: 'c',
        vehicleId: 'v1',
        purpose: Purpose.business,
        categoryId: 'delivery',
        countryCode: 'AU',
        startAt: DateTime(2026, 8, 3),
        startOdometer: 41260,
        endOdometer: 41285,
      );
      expect(journeyOutsidePeriod(t, reading), isTrue);
    });

    test('an outside journey is kept out of the period distance too', () {
      final use = periodUse(
        trips: [
          Trip(
            id: 'in',
            vehicleId: 'v1',
            purpose: Purpose.business,
            categoryId: 'delivery',
            countryCode: 'AU',
            startAt: DateTime(2026, 8, 3),
            startOdometer: 88600,
            endOdometer: 88630,
          ),
          Trip(
            id: 'out',
            vehicleId: 'v1',
            purpose: Purpose.business,
            categoryId: 'delivery',
            countryCode: 'AU',
            startAt: DateTime(2026, 11, 2),
            startOdometer: 41260,
            endOdometer: 41290,
          ),
        ],
        countryCode: 'AU',
        reading: reading,
      );
      // 30 km inside the period, not 60: the flagged journey is not counted
      // into the figures the period prints.
      expect(use.workKm, 30);
      expect(use.journeys, 1);
      expect(use.outsidePeriodJourneys, 1);
      expect(use.businessUsePct, closeTo(30 / 3750 * 100, 0.001));
    });

    test('the count reaches the period record', () {
      final use = periodUse(
        trips: [
          Trip(
            id: 'a',
            vehicleId: 'v1',
            purpose: Purpose.business,
            categoryId: 'delivery',
            countryCode: 'AU',
            startAt: DateTime(2026, 12, 14),
            startOdometer: 41260,
            endOdometer: 41285,
          ),
        ],
        countryCode: 'AU',
        reading: reading,
      );
      expect(use.outsidePeriodJourneys, 1);
    });
  });

  group('a typed distance beside an odometer pair', () {
    Trip paired({double typed = 0, double start = 88720, double end = 88750}) =>
        Trip(
          id: 'p',
          vehicleId: 'v1',
          purpose: Purpose.business,
          categoryId: 'delivery',
          countryCode: 'AU',
          startAt: DateTime(2026, 8, 6, 8),
          startOdometer: start,
          endOdometer: end,
          distance: typed,
        );

    test('the pair wins, so the two numbers cannot disagree', () {
      final t = paired(typed: 30);
      expect(t.distance, 30);
      expect(t.effectiveDistance, 30);
      // A typed number that contradicts the meter is not kept beside it.
      final wrong = paired(typed: 99);
      expect(wrong.distance, 30);
      expect(wrong.effectiveDistance, 30);
      expect(wrong.effectiveKm, 30);
    });

    test('a correction to another field cannot break the pair', () {
      final t = paired(typed: 30).copyWith(client: 'Northwind');
      expect(t.distance, 30);
      expect(t.effectiveDistance, 30);
    });

    test('without a pair the typed distance is the distance', () {
      final t = Trip(
        id: 'q',
        vehicleId: 'v1',
        purpose: Purpose.business,
        categoryId: 'delivery',
        countryCode: 'AU',
        startAt: DateTime(2026, 8, 6, 8),
        distance: 42,
      );
      expect(t.distance, 42);
      expect(t.effectiveDistance, 42);
    });

    test('the journey lines add up to the period figure the page prints',
        () async {
      final dir = await Directory.systemTemp.createTemp('mileage_sum');
      final store = await AppStore.open(dir);
      final trips = [
        for (var i = 0; i < 4; i++)
          Trip(
            id: 's$i',
            vehicleId: 'v1',
            purpose: Purpose.business,
            categoryId: 'delivery',
            countryCode: 'AU',
            startAt: DateTime(2026, 8, 3 + i, 8),
            startOdometer: 88600.0 + i * 40,
            endOdometer: 88600.0 + i * 40 + 30,
          ),
      ];
      await store.replace(AppData(
        trips: trips,
        vehicles: const [Vehicle(id: 'v1', name: 'Hilux', countryCode: 'AU')],
        categories: Category.defaults,
        settings: const AppSettings(defaultVehicleId: 'v1'),
        periodReadings: [
          PeriodReading(
            id: 'p1',
            vehicleId: 'v1',
            start: DateTime(2026, 7, 1),
            startOdometer: 88410,
            end: DateTime(2026, 9, 30),
            endOdometer: 92160,
          ),
        ],
      ));
      final controller = AppController(store);
      final reading = controller.periodReadings.first;
      final use = periodUse(
        trips: controller.trips,
        countryCode: 'AU',
        reading: reading,
      );
      final lines = controller.trips.fold<double>(
        0,
        (sum, t) => sum + t.effectiveDistance,
      );
      expect(lines, 120);
      expect(use.workKm, lines);
      expect(use.businessUsePct, closeTo(120 / 3750 * 100, 0.001));
      // And the period distance is the meter's own, not the sum of journeys.
      expect(use.totalKm, 3750);
    });
  });

  group('the range edges on the page', () {
    late Directory dir;
    late AppController controller;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('mileage_edges');
      final store = await AppStore.open(dir);
      await store.replace(AppData(
        trips: [
          for (var i = 0; i < 3; i++)
            Trip(
              id: 'in$i',
              vehicleId: 'v1',
              purpose: Purpose.business,
              categoryId: 'delivery',
              countryCode: 'AU',
              startAt: DateTime(2026, 8, 3 + i, 8),
              endAt: DateTime(2026, 8, 3 + i, 9),
              startOdometer: 88600.0 + i * 40,
              endOdometer: 88600.0 + i * 40 + 30,
            ),
          // A journey from another meter, dated after the period.
          Trip(
            id: 'out',
            vehicleId: 'v1',
            purpose: Purpose.business,
            categoryId: 'delivery',
            countryCode: 'AU',
            startAt: DateTime(2026, 11, 2, 8),
            endAt: DateTime(2026, 11, 2, 9),
            startOdometer: 41260.0,
            endOdometer: 41290.0,
          ),
        ],
        vehicles: const [
          Vehicle(id: 'v1', name: 'Hilux', countryCode: 'AU'),
        ],
        categories: Category.defaults,
        settings: const AppSettings(defaultVehicleId: 'v1'),
        periodReadings: [
          PeriodReading(
            id: 'p1',
            vehicleId: 'v1',
            start: DateTime(2026, 7, 1),
            startOdometer: 88410,
            end: DateTime(2026, 9, 30),
            endOdometer: 92160,
          ),
        ],
      ));
      controller = AppController(store);
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('a journey outside the period cannot set either edge', () {
      final edges = ReportBuilder(controller).readingEdges(
        controller.trips,
        DateTime(2026, 7, 1),
        DateTime(2026, 11, 30),
      );
      expect(edges.first, 88600.0);
      expect(edges.firstDate, '2026-08-03');
      expect(edges.last, 88710.0);
      expect(edges.lastDate, '2026-08-05');
      expect(edges.excluded, 1);
      // The impossibility the page used to print: a last reading below the
      // first.
      expect(edges.last! > edges.first!, isTrue);
    });

    test('with every journey inside the period nothing is excluded', () {
      final edges = ReportBuilder(controller).readingEdges(
        controller.trips.where((t) => t.id != 'out').toList(),
        DateTime(2026, 7, 1),
        DateTime(2026, 9, 30),
      );
      expect(edges.excluded, 0);
      expect(edges.first, 88600.0);
      expect(edges.last, 88710.0);
    });
  });
}

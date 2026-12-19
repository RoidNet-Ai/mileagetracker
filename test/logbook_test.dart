import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:mileagetracker/rates/rate_data.dart';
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
  double distanceKm = 0,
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
      distanceKm: distanceKm,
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
        AtoLogbook.gaps(trip(startOdometer: null, endOdometer: null, distanceKm: 42)),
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
            distanceKm: 30,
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
}

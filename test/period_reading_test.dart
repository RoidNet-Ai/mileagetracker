import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';

/// The odometer at a fiscal period's boundaries is evidence a date filter
/// cannot produce, so it is stored on its own and has to survive a save, a
/// reload and a correction without ever being derived from trips.
void main() {
  late Directory dir;
  late AppController controller;

  AppData base({List<PeriodReading> readings = const []}) => AppData(
        trips: const [],
        vehicles: const [
          Vehicle(id: 'v1', name: 'Van', countryCode: 'CA'),
          Vehicle(id: 'v2', name: 'Car', countryCode: 'CA'),
        ],
        categories: Category.defaults,
        settings: const AppSettings(defaultVehicleId: 'v1'),
        periodReadings: readings,
      );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mileage_period');
    final store = await AppStore.open(dir);
    await store.replace(base());
    controller = AppController(store);
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('a boundary reading survives a save and a reload', () async {
    await controller.savePeriodReading(PeriodReading(
      id: 'p1',
      vehicleId: 'v1',
      start: DateTime(2026, 1, 1),
      startOdometer: 38410,
      end: DateTime(2026, 12, 31),
      endOdometer: 48966.4,
    ));

    final reopened = await AppStore.open(dir);
    expect(reopened.data.periodReadings.length, 1);
    final r = reopened.data.periodReadings.first;
    expect(r.vehicleId, 'v1');
    expect(r.startOdometer, 38410);
    expect(r.endOdometer, 48966.4);
    expect(r.distance, closeTo(10556.4, 0.001));
  });

  test('a correction for the same vehicle and year replaces the old one',
      () async {
    for (final end in [48966.4, 48970.0]) {
      await controller.savePeriodReading(PeriodReading(
        id: 'p-$end',
        vehicleId: 'v1',
        start: DateTime(2026, 1, 1),
        startOdometer: 38410,
        end: DateTime(2026, 12, 31),
        endOdometer: end,
      ));
    }
    expect(controller.periodReadings.length, 1);
    expect(controller.periodReadings.first.endOdometer, 48970.0);
  });

  test('two vehicles keep two readings for the same period', () async {
    for (final id in ['v1', 'v2']) {
      await controller.savePeriodReading(PeriodReading(
        id: 'p-$id',
        vehicleId: id,
        start: DateTime(2026, 1, 1),
        startOdometer: 100,
        end: DateTime(2026, 12, 31),
        endOdometer: 200,
      ));
    }
    expect(controller.periodReadings.length, 2);
  });

  test('a reading is found for a range it covers and not for one it does not',
      () async {
    await controller.savePeriodReading(PeriodReading(
      id: 'p1',
      vehicleId: 'v1',
      start: DateTime(2026, 1, 1),
      startOdometer: 38410,
      end: DateTime(2026, 12, 31),
      endOdometer: 48966.4,
    ));

    expect(
      controller.periodReadingFor('v1', DateTime(2026, 12, 1), DateTime(2026, 12, 18)),
      isNotNull,
    );
    // A different vehicle has nothing, and neither does a range outside the
    // recorded period: the app must not hand back the wrong vehicle's meter.
    expect(
      controller.periodReadingFor('v2', DateTime(2026, 12, 1), DateTime(2026, 12, 18)),
      isNull,
    );
    expect(
      controller.periodReadingFor('v1', DateTime(2027, 3, 1), DateTime(2027, 3, 31)),
      isNull,
    );
  });

  test('saving a reading keeps the trips', () async {
    await controller.startTrip(odometer: 100);
    await controller.savePeriodReading(PeriodReading(
      id: 'p1',
      vehicleId: 'v1',
      start: DateTime(2026, 1, 1),
      startOdometer: 100,
      end: DateTime(2026, 12, 31),
      endOdometer: 200,
    ));
    expect(controller.trips.length, 1);
    expect(controller.periodReadings.length, 1);
  });

  test('a log written before this record existed still opens', () async {
    final file = File('${dir.path}/mileage_log.json');
    await file.writeAsString(
      '{"schemaVersion":1,"trips":[],"vehicles":[],"categories":[],"settings":{}}',
      flush: true,
    );
    final store = await AppStore.open(dir);
    expect(store.data.periodReadings, isEmpty);
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:mileagetracker/report/export.dart';

/// The export is a tax record, so the column a person reads has to say
/// "Delivery", not "delivery". The id stays in its own column because anything
/// that reads the file by machine needs the stable key, and an older file
/// without that column still lands: the label column is where it always was.
void main() {
  late Directory dir;
  late AppController controller;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('export_category');
    final store = await AppStore.open(dir);
    await store.replace(AppData(
      trips: [
        Trip(
          id: 't1',
          vehicleId: 'v1',
          purpose: Purpose.business,
          categoryId: 'delivery',
          countryCode: 'US',
          startAt: DateTime(2026, 12, 14, 8, 15),
          endAt: DateTime(2026, 12, 14, 8, 52),
          distanceKm: 41.2,
          client: 'DoorDash',
        ),
      ],
      vehicles: const [Vehicle(id: 'v1', name: 'Transit Van', countryCode: 'US')],
      categories: Category.defaults,
      settings: const AppSettings(language: 'en', defaultVehicleId: 'v1'),
    ));
    controller = AppController(store);
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('the category column carries the label and a column of its own carries the id',
      () {
    final rows = ReportBuilder(controller)
        .csvRows(trips: controller.trips, from: DateTime(2026, 12, 1), to: DateTime(2026, 12, 31));
    final header = rows.first;
    final labelColumn = header.indexOf('Category');
    final idColumn = header.indexOf('Category id');

    expect(labelColumn, isNonNegative, reason: 'the label column is gone');
    expect(idColumn, isNonNegative, reason: 'the id column is gone');
    expect(rows[1][labelColumn], 'Delivery',
        reason: 'the export still writes the raw id where a person reads');
    expect(rows[1][idColumn], 'delivery',
        reason: 'a machine reading the export lost the stable id');
  });

  test('a custom category name is what the export shows', () async {
    await controller.store.replace(AppData(
      trips: controller.trips,
      vehicles: controller.vehicles,
      categories: [
        for (final c in Category.defaults)
          if (c.id == 'delivery')
            const Category(id: 'delivery', nameKey: 'catDelivery', customName: 'Parcels')
          else
            c,
      ],
      settings: controller.settings,
    ));
    controller.notifyListeners();

    final rows = ReportBuilder(controller)
        .csvRows(trips: controller.trips, from: DateTime(2026, 12, 1), to: DateTime(2026, 12, 31));
    final header = rows.first;
    expect(rows[1][header.indexOf('Category')], 'Parcels');
    expect(rows[1][header.indexOf('Category id')], 'delivery');
  });
}

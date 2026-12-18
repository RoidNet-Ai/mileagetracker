import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/app.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';

void main() {
  late Directory dir;
  late AppController controller;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mileage_test');
    final store = await AppStore.open(dir);
    await store.replace(AppData(
      trips: const [],
      vehicles: const [
        Vehicle(id: 'v1', name: 'Van', countryCode: 'US'),
      ],
      categories: Category.defaults,
      settings: const AppSettings(language: 'en'),
    ));
    controller = AppController(store);
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  testWidgets('the drive tab starts a trip', (tester) async {
    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Start a trip'), findsWidgets);
    await tester.tap(find.text('Start a trip').last);
    await tester.pumpAndSettle();

    expect(controller.trips.length, 1);
    expect(controller.trips.first.running, isTrue);
    expect(find.text('End the trip'), findsWidgets);
  });

  testWidgets('the rates tab shows every country and its authority',
      (tester) async {
    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Rates').last);
    await tester.pumpAndSettle();

    expect(find.text('United States'), findsWidgets);
    expect(find.textContaining('Internal Revenue Service'), findsWidgets);

    // Turkey is the last country in the list, so it is built only once the
    // list has been scrolled to it.
    await tester.scrollUntilVisible(find.text('Turkey'), 300,
        scrollable: find.byType(Scrollable).last);
    expect(find.text('Turkey'), findsWidgets);
    expect(find.textContaining('Gelir'), findsWidgets);
  });

  testWidgets('a logged trip is priced and listed', (tester) async {
    final trip = Trip(
      id: 't1',
      vehicleId: 'v1',
      purpose: Purpose.business,
      categoryId: 'delivery',
      countryCode: 'US',
      startAt: DateTime(2026, 8, 3, 9, 30),
      endAt: DateTime(2026, 8, 3, 10, 15),
      distanceKm: 160.9344,
    );
    await controller.store.replace(AppData(
      trips: [trip],
      vehicles: controller.vehicles,
      categories: controller.categories,
      settings: controller.settings,
    ));
    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Trips').last);
    await tester.pumpAndSettle();

    // 100 miles at the second-half 2026 rate.
    expect(find.textContaining('76.00 USD'), findsWidgets);
  });
}

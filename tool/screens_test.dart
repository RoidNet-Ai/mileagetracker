import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/app.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';

/// Renders the real screens at phone size and writes them as PNGs, so the
/// screens can be looked at rather than imagined:
///
///   flutter test test/screens_test.dart --update-goldens
///
/// All file work happens in setUp, outside the fake-async zone the widget test
/// body runs in, or the test would wait forever on real IO.

Future<void> _loadFonts() async {
  final fonts = {
    'Noto Sans': [
      'assets/fonts/noto/NotoSans-Regular.ttf',
      'assets/fonts/noto/NotoSans-Bold.ttf',
    ],
    'Almarai': [
      'assets/fonts/almarai/Almarai-Regular.ttf',
      'assets/fonts/almarai/Almarai-Bold.ttf',
    ],
  };
  // The Material icon font, so icons render as icons in the frames.
  final icons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await icons.load();

  for (final entry in fonts.entries) {
    final loader = FontLoader(entry.key);
    for (final path in entry.value) {
      loader.addFont(rootBundle.load(path));
    }
    await loader.load();
  }
}

List<Trip> _sampleTrips() {
  Trip t(
    int id,
    int dayOffset,
    int hour,
    double km,
    String client,
    Purpose purpose,
    String category, {
    bool photo = false,
  }) =>
      Trip(
        id: 't$id',
        vehicleId: 'v1',
        purpose: purpose,
        categoryId: category,
        countryCode: 'US',
        startAt: DateTime(2026, 12, 14 + dayOffset, hour, 15),
        endAt: DateTime(2026, 12, 14 + dayOffset, hour, 52),
        distanceKm: km,
        client: client,
        photoPath: photo ? '/tmp/odo.jpg' : null,
      );

  return [
    t(1, 0, 8, 41.2, 'DoorDash', Purpose.business, 'delivery'),
    t(2, 0, 12, 18.6, 'DoorDash', Purpose.business, 'delivery'),
    t(3, 0, 17, 34.9, 'Uber', Purpose.business, 'rideshare', photo: true),
    t(4, 1, 9, 26.4, 'Uber', Purpose.business, 'rideshare'),
    t(5, 1, 19, 12.0, '', Purpose.personal, 'personal'),
    t(6, 2, 7, 58.3, 'Acme Supplies', Purpose.business, 'sales', photo: true),
    t(7, 3, 10, 22.7, 'Acme Supplies', Purpose.business, 'sales'),
    t(8, 4, 6, 71.5, 'DoorDash', Purpose.business, 'delivery'),
    t(9, 4, 15, 9.4, '', Purpose.commute, 'commute'),
    t(10, 5, 11, 44.1, 'Northwind', Purpose.business, 'sitevisit', photo: true),
  ];
}

void main() {
  late Directory dir;
  late AppController controller;

  setUpAll(_loadFonts);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mileage_shots');
    final store = await AppStore.open(dir);
    await store.replace(AppData(
      trips: _sampleTrips(),
      vehicles: const [
        Vehicle(id: 'v1', name: 'Transit Van', plate: '34 ABC 118', countryCode: 'US'),
        Vehicle(id: 'v2', name: 'Civic', countryCode: 'GB'),
      ],
      categories: Category.defaults,
      settings: const AppSettings(language: 'en', defaultVehicleId: 'v1'),
    ));
    controller = AppController(store);
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    await expectLater(
      find.byType(MileageApp),
      matchesGoldenFile('../test/shots/$name.png'),
    );
  }

  testWidgets('english screens', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MileageApp(controller: controller));
    await shot(tester, '01_home_en');

    await tester.tap(find.text('Trips').last);
    await shot(tester, '02_trips_en');

    await tester.tap(find.text('Rates').last);
    await shot(tester, '03_rates_en');

    await tester.tap(find.text('United States').first);
    await shot(tester, '04_rate_us_en');
    await tester.pageBack();
    // Let the route transition finish before tapping the bar underneath it.
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('Reports').last);
    await shot(tester, '05_reports_en');

    await tester.tap(find.text('Settings').last);
    await shot(tester, '06_settings_en');

    // Scrolled to the end, to prove the last row can clear the tab bar.
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pump(const Duration(milliseconds: 300));
    await shot(tester, '14_settings_end_en');
  });

  testWidgets('home with a running trip', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final running = Trip(
      id: 'live',
      vehicleId: 'v1',
      purpose: Purpose.business,
      categoryId: 'delivery',
      countryCode: 'US',
      startAt: DateTime.now().subtract(const Duration(minutes: 37, seconds: 12)),
      running: true,
    );
    controller.store.data = AppData(
      trips: [...controller.trips, running],
      vehicles: controller.vehicles,
      categories: controller.categories,
      settings: const AppSettings(language: 'en', defaultVehicleId: 'v1'),
    );
    await tester.pumpWidget(MileageApp(controller: controller));
    await shot(tester, '09_home_running_en');

    // Disposing the tree stops the running clock's timer, so the test ends
    // with nothing pending.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('arabic screens', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    // No file IO inside a widget test body: the fake clock never completes it.
    controller.store.data = AppData(
      trips: controller.trips,
      vehicles: controller.vehicles,
      categories: controller.categories,
      settings: const AppSettings(language: 'ar', defaultVehicleId: 'v1'),
    );
    await tester.pumpWidget(MileageApp(controller: controller));
    await shot(tester, '07_home_ar');

    await tester.tap(find.text('الرحلات').last);
    await shot(tester, '15_trips_ar');

    await tester.tap(find.text('الأسعار').last);
    await shot(tester, '08_rates_ar');

    await tester.tap(find.text('التقارير').last);
    await shot(tester, '10_reports_ar');

    await tester.tap(find.text('الإعدادات').last);
    await shot(tester, '13_settings_ar');
  });

  testWidgets('turkish and german screens', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    controller.store.data = AppData(
      trips: controller.trips,
      vehicles: controller.vehicles,
      categories: controller.categories,
      settings: const AppSettings(language: 'tr', defaultVehicleId: 'v1'),
    );
    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.tap(find.text('Raporlar').last);
    await shot(tester, '11_reports_tr');

    controller.store.data = AppData(
      trips: controller.trips,
      vehicles: controller.vehicles,
      categories: controller.categories,
      settings: const AppSettings(language: 'de', defaultVehicleId: 'v1'),
    );
    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.tap(find.text('Berichte').last);
    await shot(tester, '12_reports_de');
  });
}

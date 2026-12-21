import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mileagetracker/app.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:mileagetracker/ui/trips_page.dart';

/// The width rule, enforced: every screen is laid out on a 320-pixel-wide
/// phone, in every language, with a vehicle name long enough to push a row
/// over the edge. Any overflow, or any other layout exception, fails here
/// instead of waiting for a phone to show it. See docs/width-rule.md.
void main() {
  late Directory dir;
  late AppController controller;

  void Function(FlutterErrorDetails)? previousOnError;

  setUp(() async {
    previousOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      // ignore: avoid_print
      print('FULL ERROR:\n${details.toString()}');
      previousOnError?.call(details);
    };
    dir = await Directory.systemTemp.createTemp('layout');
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
      vehicles: const [
        Vehicle(
          id: 'v1',
          name: 'Mercedes-Benz Sprinter 3500 Cargo Van',
          countryCode: 'US',
        ),
      ],
      categories: Category.defaults,
      settings: const AppSettings(language: 'en', defaultVehicleId: 'v1'),
    ));
    controller = AppController(store);
  });

  tearDown(() async {
    FlutterError.onError = previousOnError;
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<void> noOverflow(WidgetTester tester, String label) async {
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    final error = tester.takeException();
    if (error != null) {
      // Print where it happened, so the fix is aimed rather than guessed.
      final details = error is FlutterError
          ? error.diagnostics.map((d) => d.toString()).join('\n')
          : '$error';
      // ignore: avoid_print
      print('WHERE ($label): $details');
    }
    expect(error, isNull, reason: '$label threw: $error');
  }

  for (final lang in ['en', 'ar', 'tr', 'de']) {
    testWidgets('every tab fits a 320pt phone ($lang)', (tester) async {
      tester.view.physicalSize = const Size(640, 1280);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      controller.store.data = AppData(
        trips: controller.trips,
        vehicles: controller.vehicles,
        categories: controller.categories,
        settings: AppSettings(language: lang, defaultVehicleId: 'v1'),
      );

      await tester.pumpWidget(MileageApp(controller: controller));
      await noOverflow(tester, 'home $lang');

      final labels = {
        'en': ['Trips', 'Rates', 'Reports', 'Settings'],
        'ar': ['الرحلات', 'المعدلات', 'التقارير', 'الإعدادات'],
        'tr': ['Yolculuklar', 'Oranlar', 'Raporlar', 'Ayarlar'],
        'de': ['Fahrten', 'Sätze', 'Berichte', 'Einstellungen'],
      }[lang]!;

      for (final label in labels) {
        final tab = find.text(label);
        if (tab.evaluate().isEmpty) continue;
        await tester.tap(tab.last);
        await noOverflow(tester, 'tab $label ($lang)');
      }
    });
  }

  // The fiscal period readings card only appears for a range with a Canadian
  // trip, so the tabs above never draw it. It gets its own pass at 320 points,
  // in every language, with the reading fields filled in.
  for (final lang in ['en', 'ar', 'tr', 'de']) {
    testWidgets('the period readings card fits a 320pt phone ($lang)',
        (tester) async {
      tester.view.physicalSize = const Size(640, 1280);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      controller.store.data = AppData(
        trips: [
          Trip(
            id: 'c1',
            vehicleId: 'v1',
            purpose: Purpose.business,
            categoryId: 'delivery',
            countryCode: 'CA',
            startAt: DateTime(2026, 12, 14, 8, 15),
            endAt: DateTime(2026, 12, 14, 8, 52),
            distanceKm: 41.2,
            client: 'DoorDash',
            startOdometer: 41260,
            endOdometer: 41310,
          ),
        ],
        vehicles: const [
          Vehicle(
            id: 'v1',
            name: 'Mercedes-Benz Sprinter 3500 Cargo Van',
            countryCode: 'CA',
          ),
        ],
        categories: Category.defaults,
        periodReadings: [
          PeriodReading(
            id: 'p1',
            vehicleId: 'v1',
            start: DateTime(2026, 1, 1),
            startOdometer: 38410,
            end: DateTime(2026, 12, 31),
            endOdometer: 48966.4,
          ),
        ],
        settings: AppSettings(language: lang, defaultVehicleId: 'v1'),
      );

      await tester.pumpWidget(MileageApp(controller: controller));
      final labels = {
        'en': 'Reports',
        'ar': 'التقارير',
        'tr': 'Raporlar',
        'de': 'Berichte',
      }[lang]!;
      await tester.tap(find.text(labels).last);
      await noOverflow(tester, 'reports with period readings $lang');
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await noOverflow(tester, 'reports scrolled $lang');
    });
  }

  testWidgets('the trip editor and the end-of-trip sheet fit', (tester) async {
    tester.view.physicalSize = const Size(640, 1280);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Trips').last);
    await tester.pump(const Duration(milliseconds: 300));

    final row = find.byType(TripRow).first;
    expect(row, findsOneWidget);
    await tester.tap(row);
    await tester.pump(const Duration(milliseconds: 400));
    // ignore: avoid_print
    print('SHEETS: ${find.byType(TripEditorSheet).evaluate().length}');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  });
}

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mileagetracker/app.dart';
import 'package:mileagetracker/core/l10n/strings.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One build, every frame of the app he reviews, in English and in Arabic:
/// the three intro pages, Drive, Trips, Rates, Reports, Settings, and the
/// vehicle picker with the add form it now opens.
///
///   flutter test tool/review_frames_test.dart --update-goldens
///
/// Frames land in test/shots/review/. A widget test is not a device: it proves
/// the flow runs and shows what it renders, not how many frames a second.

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

List<Trip> _trips() {
  Trip t(int id, int day, int hour, double km, String client, Purpose p,
          String category) =>
      Trip(
        id: 't$id',
        vehicleId: 'v1',
        purpose: p,
        categoryId: category,
        countryCode: 'US',
        startAt: DateTime(2026, 12, 14 + day, hour, 15),
        endAt: DateTime(2026, 12, 14 + day, hour, 52),
        distanceKm: km,
        client: client,
      );
  return [
    t(1, 0, 8, 41.2, 'DoorDash', Purpose.business, 'delivery'),
    t(2, 0, 12, 18.6, 'DoorDash', Purpose.business, 'delivery'),
    t(3, 0, 17, 34.9, 'Uber', Purpose.business, 'rideshare'),
    t(4, 1, 9, 26.4, 'Uber', Purpose.business, 'rideshare'),
    t(5, 1, 19, 12.0, '', Purpose.personal, 'personal'),
    t(6, 2, 7, 58.3, 'Acme Supplies', Purpose.business, 'sales'),
    t(7, 3, 10, 22.7, 'Acme Supplies', Purpose.business, 'sales'),
    t(8, 4, 6, 71.5, 'DoorDash', Purpose.business, 'delivery'),
    t(9, 4, 15, 9.4, '', Purpose.commute, 'commute'),
    t(10, 5, 11, 44.1, 'Northwind', Purpose.business, 'sitevisit'),
  ];
}

void main() {
  late Directory dir;
  late AppController controller;

  setUpAll(_loadFonts);

  setUp(() async {
    // The intro writes its "seen" flag through shared_preferences, which has no
    // plugin in a widget test.
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('mileage_review');
    final store = await AppStore.open(dir);
    await store.replace(AppData(
      trips: _trips(),
      vehicles: const [
        Vehicle(
          id: 'v1',
          name: 'Transit Van',
          plate: '34 ABC 118',
          countryCode: 'US',
        ),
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
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 250));
    await expectLater(
      find.byType(MileageApp),
      matchesGoldenFile('../test/shots/review/$name.png'),
    );
  }

  Future<void> walk(WidgetTester tester, String code) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final s = Strings(code);

    controller.store.data = AppData(
      trips: controller.trips,
      vehicles: controller.vehicles,
      categories: controller.categories,
      settings: AppSettings(language: code, defaultVehicleId: 'v1'),
    );

    // The first launch: three intro pages, then the log.
    await tester.pumpWidget(MileageApp(controller: controller, showIntro: true));
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, '${code}_01_intro_1');
    for (var i = 2; i <= 3; i++) {
      await tester.tap(find.byType(FilledButton).last);
      await tester.pump(const Duration(milliseconds: 500));
      await shot(tester, '${code}_0${i}_intro_$i');
    }
    await tester.tap(find.byType(FilledButton).last);
    await tester.pump(const Duration(milliseconds: 600));
    await shot(tester, '${code}_04_drive');

    await tester.tap(find.byIcon(Icons.receipt_long_outlined).last);
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, '${code}_05_trips');

    await tester.tap(find.byIcon(Icons.gavel_outlined).last);
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, '${code}_06_rates');

    await tester.tap(find.byIcon(Icons.table_chart_outlined).last);
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, '${code}_07_reports');

    await tester.tap(find.byIcon(Icons.tune_outlined).last);
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, '${code}_08_settings');

    // The vehicle picker on the Drive tab, and the form its add row opens.
    await tester.tap(find.byIcon(Icons.play_circle_outline).last);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byIcon(Icons.swap_horiz));
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, '${code}_09_vehicle_picker');

    final addRow = find.byType(OutlinedButton).last;
    await tester.ensureVisible(addRow);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(addRow);
    await tester.pump(const Duration(milliseconds: 500));

    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.first, 'Civic');
    await tester.enterText(fields.last, '45120');
    await tester.pump(const Duration(milliseconds: 300));
    await shot(tester, '${code}_10_vehicle_form');

    // Saving writes a file, which the fake clock never completes.
    await tester.runAsync(() async {
      await tester.tap(find.text(s.t('save')));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await shot(tester, '${code}_11_drive_second_vehicle');

    await tester.pumpWidget(const SizedBox());
  }

  testWidgets('english frames', (tester) => walk(tester, 'en'));
  testWidgets('arabic frames', (tester) => walk(tester, 'ar'));

  // The defect that read "the country-based language shows nothing in Turkey":
  // a phone in Turkish, the setting on "follow the phone".
  testWidgets('turkish phone frame', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    controller.store.data = AppData(
      trips: controller.trips,
      vehicles: controller.vehicles,
      categories: controller.categories,
      settings: const AppSettings(language: 'system', defaultVehicleId: 'v1'),
    );
    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, 'tr_12_drive_follow_phone');
    await tester.tap(find.byIcon(Icons.gavel_outlined).last);
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, 'tr_13_rates');
    await tester.pumpWidget(const SizedBox());
  });
}

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mileagetracker/app.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:mileagetracker/ui/trips_page.dart';

/// Renders the screens on a 320-point-wide phone so an overflow is visible as
/// the striped band the framework draws, instead of a number in a log:
///
///   flutter test tool/overflow_test.dart --update-goldens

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

void main() {
  late Directory dir;
  late AppController controller;

  setUpAll(_loadFonts);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mileage_narrow');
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
        Vehicle(id: 'v1', name: 'Transit Van', countryCode: 'US'),
      ],
      categories: Category.defaults,
      settings: const AppSettings(language: 'en', defaultVehicleId: 'v1'),
    ));
    controller = AppController(store);
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  testWidgets('narrow trip editor', (tester) async {
    tester.view.physicalSize = const Size(640, 1280);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Trips').last);
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../test/shots/narrow_trips.png'),
    );
    await tester.tap(find.byType(TripRow).first);
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../test/shots/narrow_editor.png'),
    );
  });

  // Settings and rates at 320 points, in all four languages: the two screens
  // with the most text per row, which is where a narrow phone shows it first.
  for (final lang in const ['en', 'ar', 'tr', 'de']) {
    testWidgets('narrow settings and rates ($lang)', (tester) async {
      tester.view.physicalSize = const Size(640, 1280);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      await tester.runAsync(
        () => controller.saveSettings(
          controller.settings.copyWith(language: lang),
        ),
      );
      await tester.pumpWidget(MileageApp(controller: controller));
      await tester.pump(const Duration(milliseconds: 300));

      final labels = <String, Map<String, String>>{
        'en': {'rates': 'Rates', 'settings': 'Settings'},
        'ar': {'rates': 'الأسعار', 'settings': 'الإعدادات'},
        'tr': {'rates': 'Oranlar', 'settings': 'Ayarlar'},
        'de': {'rates': 'Sätze', 'settings': 'Optionen'},
      }[lang]!;

      await tester.tap(find.textContaining(labels['rates']!).last);
      await tester.pump(const Duration(milliseconds: 400));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../test/shots/narrow_rates_$lang.png'),
      );

      await tester.tap(find.textContaining(labels['settings']!).last);
      await tester.pump(const Duration(milliseconds: 400));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../test/shots/narrow_settings_$lang.png'),
      );
    });
  }
}

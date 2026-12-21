import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mileagetracker/app.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';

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

/// Renders the real trip list at phone width. This checks presentation only,
/// not whether Android detects or records a drive.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  late Directory dir;
  late AppController controller;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('tracking_visual');
    final store = await AppStore.open(dir);
    await store.replace(AppData(
      trips: [
        Trip(
          id: 'auto-trip',
          vehicleId: 'v1',
          purpose: Purpose.business,
          categoryId: 'otherbusiness',
          countryCode: 'US',
          startAt: DateTime(2026, 12, 20, 8, 15),
          endAt: DateTime(2026, 12, 20, 8, 52),
          distanceKm: 41.2,
          autoRecorded: true,
          rejectedFixCount: 2,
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

  testWidgets('automatic trip marker and rejected-fix count render', (tester) async {
    tester.view.physicalSize = const Size(640, 1280);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Trips').last);
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.textContaining('Recorded automatically'), findsOneWidget);
    expect(find.textContaining('2 location fixes were ignored'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MileageApp),
      matchesGoldenFile('shots/auto_recorded_trip_en.png'),
    );
  });
}

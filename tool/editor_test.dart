import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mileagetracker/core/l10n/strings.dart';
import 'package:mileagetracker/core/theme/app_theme.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:mileagetracker/ui/trips_page.dart';

/// The trip editor alone, on a 320-point-wide phone. An overflow shows up here
/// as the striped band the framework draws:
///
///   flutter test tool/editor_test.dart --update-goldens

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
    dir = await Directory.systemTemp.createTemp('mileage_editor');
    final store = await AppStore.open(dir);
    await store.replace(AppData(
      trips: const [],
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

  final trip = Trip(
    id: 't1',
    vehicleId: 'v1',
    purpose: Purpose.business,
    categoryId: 'delivery',
    countryCode: 'US',
    startAt: DateTime(2026, 12, 14, 8, 15),
    endAt: DateTime(2026, 12, 14, 8, 52),
    distanceKm: 41.2,
    client: 'DoorDash',
  );

  testWidgets('narrow editor', (tester) async {
    tester.view.physicalSize = const Size(640, 1280);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(AppScope(
      controller: controller,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.build(Brightness.light),
        locale: const Locale('en'),
        supportedLocales: Strings.supported.map(Locale.new).toList(),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: TripEditorSheet(trip: trip, controller: controller),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../test/shots/narrow_editor_sheet.png'),
    );
  });
}

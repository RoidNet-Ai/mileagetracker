import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/app.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';

/// Frames of the motion in flight, so it can be looked at rather than argued
/// about:
///
///   flutter test tool/motion_shots_test.dart --update-goldens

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
    dir = await Directory.systemTemp.createTemp('motion_shots');
    final store = await AppStore.open(dir);
    await store.replace(AppData(
      trips: [
        Trip(
          id: 't1',
          vehicleId: 'v1',
          purpose: Purpose.business,
          categoryId: 'delivery',
          countryCode: 'US',
          startAt: DateTime.now().subtract(const Duration(hours: 3)),
          endAt: DateTime.now().subtract(const Duration(hours: 2)),
          distanceKm: 44.1,
          client: 'Northwind',
        ),
        Trip(
          id: 't2',
          vehicleId: 'v1',
          purpose: Purpose.business,
          categoryId: 'delivery',
          countryCode: 'US',
          startAt: DateTime.now().subtract(const Duration(days: 2, hours: 4)),
          endAt: DateTime.now().subtract(const Duration(days: 2, hours: 3)),
          distanceKm: 31.0,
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

  testWidgets('motion frames', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    await expectLater(
      find.byType(MileageApp),
      matchesGoldenFile('../test/shots/motion_home_090ms.png'),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MileageApp),
      matchesGoldenFile('../test/shots/motion_home_rest.png'),
    );

    await tester.tap(find.text('Rates').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('United States').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    await expectLater(
      find.byType(MileageApp),
      matchesGoldenFile('../test/shots/motion_route_070ms.png'),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MileageApp),
      matchesGoldenFile('../test/shots/motion_route_rest.png'),
    );
  });
}

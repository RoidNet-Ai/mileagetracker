import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mileagetracker/app.dart';
import 'package:mileagetracker/core/l10n/strings.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';

/// Renders the three intro pages, so they can be looked at:
///
///   flutter test tool/intro_test.dart --update-goldens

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
    dir = await Directory.systemTemp.createTemp('mileage_intro');
    final store = await AppStore.open(dir);
    await store.replace(AppData(
      trips: const [],
      vehicles: const [Vehicle(id: 'v1', name: 'Transit Van', countryCode: 'US')],
      categories: Category.defaults,
      settings: const AppSettings(language: 'en', defaultVehicleId: 'v1'),
    ));
    controller = AppController(store);
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  for (final lang in ['en', 'ar']) {
    testWidgets('intro $lang', (tester) async {
      tester.view.physicalSize = const Size(1080, 2280);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      controller.store.data = AppData(
        trips: controller.trips,
        vehicles: controller.vehicles,
        categories: controller.categories,
        settings: AppSettings(language: lang, defaultVehicleId: 'v1'),
      );

      await tester.pumpWidget(MileageApp(controller: controller, showIntro: true));
      for (var i = 0; i < 3; i++) {
        // Two frames: the first lets the entrance timers fire, the second lets
        // the animations that started on those timers run to the end.
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pump(const Duration(milliseconds: 900));
        // Long enough that the last staggered bar has finished growing: a
        // frame caught mid-animation would misrepresent the page.
        await tester.pump(const Duration(milliseconds: 900));
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('../test/shots/intro_${lang}_$i.png'),
        );
        if (i < 2) {
          await tester.tap(find.text(Strings(lang).t('introNext')));
          await tester.pump(const Duration(milliseconds: 500));
          await tester.pump(const Duration(milliseconds: 200));
        }
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
}

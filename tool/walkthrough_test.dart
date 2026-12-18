import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mileagetracker/app.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Walks the app the way a first-time user meets it: a cold store with no
/// vehicle, the three intro pages, adding a vehicle, recording a trip, the
/// reports page, and the language switch to Arabic and back. Every step is
/// rendered to test/shots/walk/ so the walk can be looked at, not imagined:
///
///   flutter test tool/walkthrough_test.dart --update-goldens
///
/// A widget test is not a device: it proves the flow runs and nothing throws,
/// and it shows the frames. It does not measure frames per second.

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
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('mileage_walk');
    final store = await AppStore.open(dir);
    // A cold install: no vehicle, no trip, nothing chosen yet.
    await store.replace(AppData(
      trips: const [],
      vehicles: const [],
      categories: Category.defaults,
      settings: const AppSettings(language: 'en'),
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
      matchesGoldenFile('../test/shots/walk/$name.png'),
    );
  }


  /// Taps something that writes to the store. The store's write is real file
  /// IO, which the fake clock never completes on its own, so the future that
  /// closes the dialog or ends the trip would hang. runAsync lets it finish.
  Future<void> tapWriting(WidgetTester tester, Finder finder) async {
    await tester.runAsync(() async {
      await tester.tap(finder);
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('a first launch, walked to a finished trip', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MileageApp(controller: controller, showIntro: true),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, 'w01_intro_1');

    await tester.tap(find.text('Next'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, 'w02_intro_2');

    await tester.tap(find.text('Next'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, 'w03_intro_3');

    await tester.tap(find.text('Start logging'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, 'w04_home_no_vehicle');

    // The empty Drive tab has to be able to fix itself.
    expect(find.text('Add a vehicle'), findsWidgets);
    await tester.tap(find.widgetWithText(FilledButton, 'Add a vehicle').first);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, 'w05_add_vehicle');

    await tester.enterText(find.byType(TextField).at(0), 'Transit Van');
    await tapWriting(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(controller.vehicles.length, 1);
    await shot(tester, 'w06_home_vehicle');

    await tapWriting(tester, find.text('Start a trip').last);
    expect(controller.trips.first.running, isTrue);
    await shot(tester, 'w07_trip_running');

    await tapWriting(tester, find.text('End the trip').last);
    await shot(tester, 'w08_save_sheet');

    // Odometer first, distance second.
    await tester.enterText(find.byType(TextField).at(1), '18.4');
    await tapWriting(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(controller.trips.first.running, isFalse);
    await shot(tester, 'w09_trip_saved');

    await tester.tap(find.text('Reports').last);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, 'w10_reports_en');

    await tester.tap(find.text('Settings').last);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tapWriting(tester, find.text('العربية'));
    expect(controller.settings.language, 'ar');
    await shot(tester, 'w11_settings_ar');

    await tester.tap(find.textContaining('القيادة').last);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, 'w12_home_ar');

    await tester.tap(find.textContaining('التقارير').last);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, 'w13_reports_ar');

    await tester.tap(find.textContaining('الإعدادات').last);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tapWriting(tester, find.text('English'));
    expect(controller.settings.language, 'en');
    await shot(tester, 'w14_settings_en_again');

    await tester.pumpWidget(const SizedBox());
  });
}

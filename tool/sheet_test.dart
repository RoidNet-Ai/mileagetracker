import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/core/l10n/strings.dart';
import 'package:mileagetracker/core/theme/app_theme.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:mileagetracker/ui/home_page.dart';
import 'package:material_ui/material_ui.dart';

/// Renders the end-of-trip sheet in every language, collapsed and expanded,
/// so the fields the tax record needs can be looked at:
///
///   flutter test tool/sheet_test.dart --update-goldens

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
    dir = await Directory.systemTemp.createTemp('mileage_sheet');
    final store = await AppStore.open(dir);
    await store.replace(AppData(
      trips: const [],
      vehicles: const [
        Vehicle(id: 'v1', name: 'Transit Van', plate: '34 ABC 118', countryCode: 'US'),
      ],
      categories: Category.defaults,
      settings: const AppSettings(language: 'en', defaultVehicleId: 'v1'),
    ));
    controller = AppController(store);
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  final running = Trip(
    id: 'live',
    vehicleId: 'v1',
    purpose: Purpose.business,
    categoryId: 'otherbusiness',
    countryCode: 'US',
    startAt: DateTime(2026, 12, 18, 17, 12),
    running: true,
  );

  Widget harness(String lang) => AppScope(
        controller: controller,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.build(Brightness.light, arabic: lang == 'ar'),
          locale: Locale(lang),
          supportedLocales: Strings.supported.map(Locale.new).toList(),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => showModalBottomSheet<Trip>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => SaveTripSheet(trip: running),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../test/shots/$name.png'),
    );
  }

  for (final lang in ['en', 'ar', 'tr', 'de']) {
    testWidgets('sheet $lang', (tester) async {
      tester.view.physicalSize = const Size(1080, 2280);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(harness(lang));
      await tester.tap(find.text('open'));
      await tester.pump(const Duration(milliseconds: 400));
      await shot(tester, 'sheet_${lang}_collapsed');

      final strings = Strings(lang);
      await tester.tap(find.text(strings.t('addDetails')));
      await shot(tester, 'sheet_${lang}_expanded');
    });
  }
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mileagetracker/app.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';

/// Diagnosis harness: opens the real app, taps a control, and reports what
/// actually happened. File work stays in setUp, outside the fake clock.
void main() {
  late Directory dir;
  late AppController controller;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('diag');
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

  testWidgets('add vehicle button opens a dialog', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Settings').last);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.scrollUntilVisible(find.text('New vehicle'), 200,
        scrollable: find.byType(Scrollable).last);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('New vehicle'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    // ignore: avoid_print
    print('DIALOGS: ${find.byType(AlertDialog).evaluate().length}');
    // ignore: avoid_print
    print('EXCEPTION: ${tester.takeException()}');
  });

  testWidgets('language switch repaints at once', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Settings').last);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.scrollUntilVisible(find.text('العربية'), 100,
        scrollable: find.byType(Scrollable).last);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('العربية'));
    await tester.pump();
    // ignore: avoid_print
    print('AFTER ONE FRAME arabic visible: '
        '${find.text('الإعدادات').evaluate().isNotEmpty}');
    await tester.pump(const Duration(milliseconds: 200));
    // ignore: avoid_print
    print('AFTER 200ms arabic visible: '
        '${find.text('الإعدادات').evaluate().isNotEmpty}');
    // ignore: avoid_print
    print('LANGUAGE NOW: ${controller.settings.language}');
  });
}

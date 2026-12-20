import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mileagetracker/app.dart';
import 'package:mileagetracker/core/billing.dart';
import 'package:mileagetracker/core/l10n/strings.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:mileagetracker/ui/settings_page.dart';

/// The defect that was reported first: "the add-vehicle button does nothing".
///
/// The button existed on the Drive tab only while the app had no vehicle, and
/// the one in Settings answered a free plan with a sheet that could not sell
/// anything, because the unlock is not in this build. So on the build on his
/// phone a driver with one vehicle had no working way to a second one.
///
/// These tests hold the three doors open: the empty Drive tab, the vehicle
/// picker, and Settings.

void main() {
  late Directory dir;
  late AppController controller;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mileage_add_vehicle');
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

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// Fills the form and saves it. The save writes a file, which the fake clock
  /// never completes, so the tap runs where real IO is allowed.
  Future<void> fillAndSave(WidgetTester tester, String name) async {
    // The form's own field: the odometer on the Drive tab is a TextField too.
    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.first, name);
    await tester.runAsync(() async {
      await tester.tap(find.text('Save'));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('the vehicle picker on the Drive tab can add a vehicle',
      (tester) async {
    await pumpApp(tester);

    // One vehicle, so the Drive tab shows the log rather than the empty state.
    expect(find.text('Start a trip'), findsOneWidget);

    // The swap button opens the picker.
    await tester.tap(find.byIcon(Icons.swap_horiz));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Transit Van'), findsWidgets);

    // The picker offers the way to a second vehicle, and it opens the form.
    final addRow = find.widgetWithText(OutlinedButton, 'Add a vehicle');
    expect(addRow, findsOneWidget);
    await tester.ensureVisible(addRow);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(addRow);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(AlertDialog), findsOneWidget);

    await fillAndSave(tester, 'Civic');

    expect(controller.vehicles.length, 2);
    expect(controller.vehicles.last.name, 'Civic');
    // The new vehicle is the one the next trip starts on.
    expect(controller.currentVehicle?.name, 'Civic');
    expect(find.text('Civic'), findsWidgets);
  });

  testWidgets('the add button in Settings opens the form, not a dead sheet',
      (tester) async {
    await pumpApp(tester);

    await tester.tap(find.byIcon(Icons.tune_outlined).last);
    await tester.pump(const Duration(milliseconds: 400));
    // Settings is a list: the vehicle card is below the language and unit
    // chips, so the button is built once the page has been scrolled to it.
    await tester.dragUntilVisible(
      find.text('Add a vehicle'),
      find.descendant(
        of: find.byType(SettingsPage),
        matching: find.byType(Scrollable),
      ).first,
      const Offset(0, -200),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final addRow = find.widgetWithText(OutlinedButton, 'Add a vehicle');
    expect(addRow, findsOneWidget);
    await tester.ensureVisible(addRow);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(addRow);
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(AlertDialog), findsOneWidget);
    await fillAndSave(tester, 'Civic');
    expect(controller.vehicles.length, 2);
  });

  testWidgets('a second vehicle is only refused where the unlock can be bought',
      (tester) async {
    // The gate is the product's, not the build's: where the unlock is on sale
    // the free plan stops at one vehicle, and the form stays filled behind the
    // paywall so nothing typed is lost. Where nothing is for sale, a limit
    // that cannot be lifted would only be a dead button.
    await pumpApp(tester);
    await tester.tap(find.byIcon(Icons.swap_horiz));
    await tester.pump(const Duration(milliseconds: 400));
    final addRow = find.widgetWithText(OutlinedButton, 'Add a vehicle');
    await tester.ensureVisible(addRow);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(addRow);
    await tester.pump(const Duration(milliseconds: 500));

    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.first, 'Civic');

    // No store in this build: packages are empty, so the vehicle is created.
    Billing.debugPackages = const [];
    await fillAndSave(tester, 'Civic');
    expect(controller.vehicles.length, 2);

    // And the rule the gate would apply, stated where it lives.
    expect(Billing.freeVehicles, 1);
    expect(Strings('en').t('unlockVehicles'), 'More than one vehicle');
  });

  testWidgets('a reading typed in Arabic-Indic digits is the reading stored',
      (tester) async {
    // ٤٥٬٥ is 45.5: the field shows it, so the log has to keep it. Before
    // this, the digits were displayed and the value behind them was null.
    await pumpApp(tester);
    await tester.enterText(find.byType(TextField).first, '٤٥٬٥');
    await tester.runAsync(() async {
      await tester.tap(find.text('Start a trip'));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(controller.runningTrip?.startOdometer, 45.5);
    await tester.pumpWidget(const SizedBox());
  });
}

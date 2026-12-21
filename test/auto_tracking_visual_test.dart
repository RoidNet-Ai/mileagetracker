import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mileagetracker/app.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:mileagetracker/ui/trips_page.dart';

/// Captures the actual trip row for visual inspection. This only checks Flutter
/// presentation and does not stand in for an Android tracking test.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late AppController controller;
  final boundaryKey = GlobalKey();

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

    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: MileageApp(controller: controller),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Trips').last);
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.textContaining('Recorded automatically'), findsOneWidget);
    expect(find.textContaining('2 location fixes were ignored'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(boundaryKey));
    final image = await boundary.toImage(pixelRatio: 2.0);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    expect(bytes, isNotNull);

    await tester.runAsync(() async {
      final output = File('build/visual/auto-recorded-trip.png');
      await output.parent.create(recursive: true);
      await output.writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
    });
  });
}

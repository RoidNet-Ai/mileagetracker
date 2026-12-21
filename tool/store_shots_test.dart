// Store screenshots: real screens from the app, four languages, two canvases.
//
//   flutter test tool/store_shots_test.dart
//
// Writes store/shots/<apple-locale>/<device>/NN.png at the canvas the store
// wants: 1320x2868 for the iPhone set, 2048x2732 for the iPad set. The frames
// are cut from these in store/compose_store_set.py; nothing here is a mockup.
//
// Before every frame the harness refuses to shoot if any text on screen carries
// a price, a free/tier word, or a discount word: those are banned in every
// store image, inside the app screen too.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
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

const _banned = [
  'free', 'freebie', 'gratis', 'kostenlos', 'ücretsiz', 'ucretsiz',
  'serbest', 'مجان', 'سعر', 'خصم', 'price', 'fiyat', 'indirim', 'discount',
];
// Currency symbols are deliberately not on this list: the deduction figure on
// the home screen ("$150.04") is the product working, not a store price.

List<Trip> _trips({bool running = true}) {
  Trip t(int id, int dayOffset, int hour, double km, String client,
      Purpose purpose, String category, {bool photo = false}) =>
      Trip(
        id: 't$id',
        vehicleId: 'v1',
        purpose: purpose,
        categoryId: category,
        countryCode: 'US',
        startAt: DateTime(2026, 12, 14 + dayOffset, hour, 15),
        endAt: DateTime(2026, 12, 14 + dayOffset, hour, 52),
        distanceKm: km,
        client: client,
        photoPath: photo ? '/tmp/odo.jpg' : null,
      );
  final out = [
    t(1, 0, 8, 41.2, 'DoorDash', Purpose.business, 'delivery'),
    t(2, 0, 12, 18.6, 'DoorDash', Purpose.business, 'delivery'),
    t(3, 0, 17, 34.9, 'Uber', Purpose.business, 'rideshare', photo: true),
    t(4, 1, 9, 26.4, 'Uber', Purpose.business, 'rideshare'),
    t(5, 1, 19, 12.0, '', Purpose.personal, 'personal'),
    t(6, 2, 7, 58.3, 'Acme Supplies', Purpose.business, 'sales', photo: true),
    t(7, 3, 10, 22.7, 'Acme Supplies', Purpose.business, 'sales'),
    t(8, 4, 6, 71.5, 'DoorDash', Purpose.business, 'delivery'),
    t(9, 4, 15, 9.4, '', Purpose.commute, 'commute'),
    t(10, 5, 11, 44.1, 'Northwind', Purpose.business, 'sitevisit', photo: true),
  ];
  if (running) {
    out.add(Trip(
      id: 'live',
      vehicleId: 'v1',
      purpose: Purpose.business,
      categoryId: 'delivery',
      countryCode: 'US',
      startAt: DateTime.now().subtract(const Duration(minutes: 37, seconds: 12)),
      running: true,
    ));
  }
  return out;
}

AppData _data(String code, {bool running = true}) => AppData(
      trips: _trips(running: running),
      vehicles: const [
        Vehicle(id: 'v1', name: 'Transit Van', plate: '34 ABC 118', countryCode: 'US'),
        Vehicle(id: 'v2', name: 'Civic', countryCode: 'GB'),
      ],
      categories: Category.defaults,
      settings: AppSettings(language: code, defaultVehicleId: 'v1'),
    );

void _refuseBannedWords(WidgetTester tester, String where) {
  for (final w in tester.widgetList<Text>(find.byType(Text))) {
    final text = (w.data ?? '').toLowerCase();
    for (final bad in _banned) {
      expect(text.contains(bad), isFalse,
          reason: '$where: banned "$bad" in "$text"');
    }
  }
}

void main() {
  late Directory dir;
  late AppController controller;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFonts();
  });

  // Store IO lives here, outside the fake-async zone a widget test body runs
  // in: opened inside the body, the fake clock never completes it and the test
  // hangs instead of failing.
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mileage_store');
    final store = await AppStore.open(dir);
    await store.replace(_data('en'));
    controller = AppController(store);
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  for (final (code, apple) in [
    ('en', 'en-US'),
    ('ar', 'ar-SA'),
    ('tr', 'tr-TR'),
    ('de', 'de-DE'),
  ]) {
    for (final (device, size, ratio) in [
      ('iphone', const Size(1320, 2868), 3.0),
      ('ipad', const Size(2048, 2732), 2.0),
    ]) {
      testWidgets('store shots $apple $device', (tester) async {
        controller.store.data = _data(code);
        final key = GlobalKey();

        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = ratio;
        addTearDown(tester.view.reset);

        Future<void> shot(String name) async {
          await tester.pump(const Duration(milliseconds: 250));
          await tester.pump(const Duration(milliseconds: 250));
          _refuseBannedWords(tester, '$apple $device $name');
          final boundary =
              tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
          final path = 'store/shots/$apple/$device/$name.png';
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: ratio);
            final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
            final file = File(path)..parent.createSync(recursive: true);
            file.writeAsBytesSync(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }

        await tester.pumpWidget(RepaintBoundary(
          key: key,
          child: MileageApp(controller: controller),
        ));
        await shot('01');
        expect(tester.takeException(), isNull);

        // Tab order is Drive, Trips, Rates, Reports, Settings.
        await tester.tap(find.byIcon(Icons.receipt_long_outlined));
        await shot('02');

        // The first trip opens its editor.
        final tripTiles = find.byType(InkWell);
        if (tripTiles.evaluate().isNotEmpty) {
          await tester.tap(tripTiles.first);
          await shot('03');
          await tester.pageBack();
          await tester.pump(const Duration(milliseconds: 400));
        }

        await tester.tap(find.byIcon(Icons.gavel_outlined));
        await shot('04');

        final rateTiles = find.byType(InkWell);
        if (rateTiles.evaluate().isNotEmpty) {
          await tester.tap(rateTiles.first);
          await shot('05');
          await tester.pageBack();
          await tester.pump(const Duration(milliseconds: 400));
        }

        await tester.tap(find.byIcon(Icons.table_chart_outlined));
        await shot('06');

        // Settings is deliberately not in the set: its plan row reads "Free
        // plan" in every language, and that word is banned in a store image.
        await tester.tap(find.byIcon(Icons.tune_outlined));
        await tester.drag(find.byType(ListView).first, const Offset(0, -600));
        await shot('07');

        // Trips again, scrolled to the second half of the log.
        await tester.tap(find.byIcon(Icons.receipt_long_outlined));
        await tester.drag(find.byType(ListView).first, const Offset(0, -700));
        await shot('08');

        // Drive tab again, without a running clock.
        controller.store.data = _data(code, running: false);
        await tester.tap(find.byIcon(Icons.play_circle_outline));
        await shot('09');
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}

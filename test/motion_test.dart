import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mileagetracker/app.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:mileagetracker/ui/artwork.dart';
import 'package:mileagetracker/ui/intro.dart';
import 'package:mileagetracker/ui/motion.dart';
import 'package:mileagetracker/ui/rates_page.dart';

/// Motion has to be provable, or the next refactor deletes it and nobody
/// notices. Each test here fails if the animation it covers is taken away:
///
///   * a figure that jumps instead of counting has the same value mid-flight
///     as at the end, so the "not there yet" assertion fails;
///   * a bar that is drawn at full height has no growth to measure;
///   * a page transition without movement has no scale to be less than one;
///   * a control that ignores touch never shrinks;
///   * a loop never lets the frame settle, so pumpAndSettle times out.
///
/// And the last test is the one that matters most: with reduce-motion on,
/// every one of those is already at rest on the first frame.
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
  setUpAll(_loadFonts);

  late Directory dir;
  late AppController controller;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('motion');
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
          startAt: DateTime.now().subtract(const Duration(days: 1, hours: 5)),
          endAt: DateTime.now().subtract(const Duration(days: 1, hours: 4)),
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

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
  }

  void reduceMotion(WidgetTester tester) {
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
  }

  List<double> barHeights(WidgetTester tester) {
    final bars = find.descendant(
      of: find.byType(WeekBars),
      matching: find.byType(Container),
    );
    return [
      for (var i = 0; i < bars.evaluate().length; i++)
        tester.getSize(bars.at(i)).height,
    ];
  }

  testWidgets('a figure counts to its new value instead of jumping',
      (tester) async {
    phone(tester);
    var value = 27.4;
    late StateSetter setValue;
    await tester.pumpWidget(MaterialApp(
      home: StatefulBuilder(
        builder: (context, setState) {
          setValue = setState;
          return Scaffold(
            body: Center(
              child: AnimatedFigure(
                value: value,
                format: (v) => v.toStringAsFixed(1),
                label: 'Distance',
              ),
            ),
          );
        },
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('27.4'), findsOneWidget);

    setValue(() => value = 88.8);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(
      find.text('88.8'),
      findsNothing,
      reason: 'the figure jumped straight to its new value, so it is not '
          'counting',
    );
    final midway = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .firstWhere((d) => d != 'Distance');
    expect(midway, isNot('27.4'));
    expect(midway, isNot('88.8'));

    await tester.pumpAndSettle();
    expect(find.text('88.8'), findsOneWidget);
  });

  testWidgets('the day figure on the Drive screen is one of those figures',
      (tester) async {
    phone(tester);
    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.pumpAndSettle();
    expect(find.byType(AnimatedFigure), findsWidgets);
  });

  testWidgets('the week bars grow into place, staggered', (tester) async {
    phone(tester);
    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));

    final early = barHeights(tester);
    expect(early, isNotEmpty);
    final tallestEarly = early.reduce((a, b) => a > b ? a : b);

    await tester.pumpAndSettle();
    final settled = barHeights(tester);
    final tallestSettled = settled.reduce((a, b) => a > b ? a : b);

    expect(
      tallestEarly,
      lessThan(tallestSettled),
      reason: 'the bars were already full height, so they are not growing',
    );
  });

  testWidgets('a pushed page arrives with movement, not a slide',
      (tester) async {
    phone(tester);
    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Rates').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('United States').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));

    final scale = tester
        .widgetList<ScaleTransition>(
          find.ancestor(
            of: find.byType(CountryRatePage),
            matching: find.byType(ScaleTransition),
          ),
        )
        .map((s) => s.scale.value)
        .where((v) => v < 1.0);
    expect(
      scale,
      isNotEmpty,
      reason: 'the incoming page is at full size 60ms into the transition, so '
          'the route has no movement',
    );

    await tester.pumpAndSettle();
    final atRest = tester
        .widgetList<ScaleTransition>(
          find.ancestor(
            of: find.byType(CountryRatePage),
            matching: find.byType(ScaleTransition),
          ),
        )
        .map((s) => s.scale.value);
    expect(atRest.every((v) => (v - 1.0).abs() < 0.001), isTrue,
        reason: 'the page never settles at full size');
  });

  testWidgets('the primary control answers a finger', (tester) async {
    phone(tester);
    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.pumpAndSettle();

    final button = find.text('Start a trip');
    expect(button, findsOneWidget);

    final gesture = await tester.startGesture(tester.getCenter(button));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    final pressed = tester
        .widgetList<AnimatedScale>(
          find.ancestor(
            of: find.byType(FilledButton),
            matching: find.byType(AnimatedScale),
          ),
        )
        .map((s) => s.scale)
        .toList();
    expect(pressed, isNotEmpty, reason: 'the start button is not pressable');
    expect(
      pressed.any((s) => s < 1.0),
      isTrue,
      reason: 'the control did not shrink under the finger',
    );

    await gesture.up();
    await tester.pumpAndSettle();
    final released = tester
        .widgetList<AnimatedScale>(
          find.ancestor(
            of: find.byType(FilledButton),
            matching: find.byType(AnimatedScale),
          ),
        )
        .map((s) => s.scale);
    expect(released.every((s) => (s - 1.0).abs() < 0.001), isTrue,
        reason: 'the control never came back to rest');
  });

  testWidgets('nothing loops: every screen comes to rest', (tester) async {
    phone(tester);
    // The intro is where the loop was: the road marker travelled forever, so
    // pumpAndSettle could never return.
    await tester.pumpWidget(
      MileageApp(controller: controller, showIntro: true),
    );
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);

    for (final page in [0, 1, 2]) {
      if (page > 0) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
      expect(find.byType(IntroPages), findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isFalse,
          reason: 'intro page $page keeps a frame scheduled');
    }
  });

  testWidgets('reduce motion: everything is at rest on the first frame',
      (tester) async {
    phone(tester);
    reduceMotion(tester);

    await tester.pumpWidget(MileageApp(controller: controller));
    await tester.pump();

    // No ticker may be running, and the bars are already where they belong.
    expect(tester.binding.hasScheduledFrame, isFalse);
    final first = barHeights(tester);
    final tallest = first.reduce((a, b) => a > b ? a : b);

    await tester.pumpAndSettle();
    final settled = barHeights(tester);
    expect(barHeights(tester), settled);
    expect(tallest, settled.reduce((a, b) => a > b ? a : b),
        reason: 'the bars were still growing with reduce motion on');

    // A pushed page under reduce motion is instant: no scale, ever.
    await tester.tap(find.text('Rates').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('United States').first);
    await tester.pump();
    final scales = tester
        .widgetList<ScaleTransition>(
          find.ancestor(
            of: find.byType(CountryRatePage),
            matching: find.byType(ScaleTransition),
          ),
        )
        .map((s) => s.scale.value);
    expect(scales.every((v) => (v - 1.0).abs() < 0.001), isTrue,
        reason: 'the route still scales with reduce motion on');
  });
}

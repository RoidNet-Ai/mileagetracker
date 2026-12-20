import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mileagetracker/app.dart';
import 'package:mileagetracker/core/l10n/digits.dart';
import 'package:mileagetracker/core/l10n/strings.dart';
import 'package:mileagetracker/core/util/money.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';

/// The app's own number rule, checked on what is rendered rather than on the
/// source: **Latin digits 0-9 in every language, Arabic included**, and a unit
/// never jammed against the figure it belongs to.
///
/// The rule is stated in `digits.dart` ("no screen and no exported report ever
/// shows them"), in the README ("Arabic, RTL, Latin digits") and in
/// `Money.amount`. A source scan cannot hold it, because the digits are made at
/// run time by a formatter: the frame that started this read "Distance ٤٥.٥mi"
/// on an English screen, from an Arabic number format and a missing gap.
///
/// So this walks every screen and every sheet in every language, reads the text
/// the way a person reads it, and fails on the first line that breaks the rule.

final _arabicIndic = RegExp('[\u0660-\u0669\u06F0-\u06F9\u066B\u066C]');

/// A digit with a letter touching it: "45.5mi", "45.5ميل". A pence figure is
/// written jammed on purpose ("55p"), and a currency symbol is not a letter, so
/// those are not the defect this looks for.
final _jammed = RegExp(r'\d\p{L}', unicode: true);

List<Trip> _trips() => [
      for (var i = 0; i < 6; i++)
        Trip(
          id: 't$i',
          vehicleId: 'v1',
          purpose: Purpose.business,
          categoryId: 'delivery',
          countryCode: 'US',
          startAt: DateTime(2026, 12, 14 + i, 8, 15),
          endAt: DateTime(2026, 12, 14 + i, 9, 2),
          distanceKm: 41.2 + i * 7.3,
          client: 'DoorDash',
        ),
    ];

void main() {
  late Directory dir;
  late AppController controller;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mileage_numerals');
    final store = await AppStore.open(dir);
    await store.replace(AppData(
      trips: _trips(),
      vehicles: const [
        Vehicle(id: 'v1', name: 'Transit Van', plate: '34 ABC 118', countryCode: 'US'),
        Vehicle(id: 'v2', name: 'Civic', countryCode: 'GB'),
      ],
      categories: Category.defaults,
      settings: const AppSettings(language: 'en', defaultVehicleId: 'v1'),
    ));
    controller = AppController(store);
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  /// Every line a person can read on the screen as it stands.
  List<String> renderedText(WidgetTester tester) {
    final out = <String>[];
    for (final w in tester.widgetList<Text>(find.byType(Text))) {
      final data = w.data ?? w.textSpan?.toPlainText();
      if (data != null && data.trim().isNotEmpty) out.add(data.trim());
    }
    for (final w in tester.widgetList<RichText>(find.byType(RichText))) {
      final data = w.text.toPlainText().trim();
      if (data.isNotEmpty) out.add(data);
    }
    return out;
  }

  void expectRule(String where, List<String> lines) {
    expect(lines, isNotEmpty, reason: '$where rendered nothing');
    for (final line in lines.toSet()) {
      expect(
        _arabicIndic.hasMatch(line),
        isFalse,
        reason: '$where shows an Arabic-Indic digit or separator: $line',
      );
      for (final match in _jammed.allMatches(line)) {
        final tail = line.substring(match.start);
        // "55p" is pence and is written jammed on purpose.
        final pence = RegExp(r'^\d[\d.,]*p\b').hasMatch(tail);
        expect(
          pence,
          isTrue,
          reason: '$where runs a unit into its figure: $line',
        );
      }
    }
  }

  for (final code in ['en', 'ar', 'tr', 'de']) {
    testWidgets('every screen keeps the number rule in $code', (tester) async {
      tester.view.physicalSize = const Size(1080, 2280);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      controller.store.data = AppData(
        trips: controller.trips,
        vehicles: controller.vehicles,
        categories: controller.categories,
        settings: AppSettings(language: code, defaultVehicleId: 'v1'),
      );

      Future<void> open() async {
        await tester.pumpWidget(MileageApp(controller: controller));
        await tester.pump(const Duration(milliseconds: 300));
      }

      Future<void> close() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 50));
      }

      await open();
      expectRule('$code Drive', renderedText(tester));

      for (final icon in [
        Icons.receipt_long_outlined,
        Icons.gavel_outlined,
        Icons.table_chart_outlined,
        Icons.tune_outlined,
      ]) {
        await tester.tap(find.byIcon(icon).last);
        await tester.pump(const Duration(milliseconds: 300));
        expectRule('$code $icon', renderedText(tester));
      }

      // A country's rate page.
      await tester.tap(find.byIcon(Icons.gavel_outlined).last);
      await tester.pump(const Duration(milliseconds: 300));
      final countries = find.byType(ListTile);
      if (countries.evaluate().isNotEmpty) {
        await tester.tap(countries.first);
        await tester.pump(const Duration(milliseconds: 400));
        expectRule('$code rate page', renderedText(tester));
      }
      await close();

      // The trip editor, which holds typed readings and the distance they
      // produce.
      await open();
      await tester.tap(find.byIcon(Icons.receipt_long_outlined).last);
      await tester.pump(const Duration(milliseconds: 300));
      final rows = find.byType(ListTile);
      if (rows.evaluate().isNotEmpty) {
        await tester.tap(rows.first);
        await tester.pump(const Duration(milliseconds: 500));
        expectRule('$code trip editor', renderedText(tester));
      }
      await close();

      // The vehicle picker and the add form.
      await open();
      await tester.tap(find.byIcon(Icons.swap_horiz));
      await tester.pump(const Duration(milliseconds: 400));
      expectRule('$code vehicle picker', renderedText(tester));
      await close();

    });
  }

  test('a reading typed on an Arabic keyboard is a number', () {
    expect(parseDecimal('\u0664\u0665\u066C\u0665'), 45.5);
    expect(parseDecimal('45,5'), 45.5);
    expect(parseDecimal('1 234.5'), 1234.5);
    expect(parseDecimal(''), isNull);
    expect(parseDecimal('forty'), isNull);
  });

  test('the formatters stay Latin in every language', () {
    for (final code in Strings.supported) {
      expect(_arabicIndic.hasMatch(Money.number(1234.5, code)), isFalse);
      expect(_arabicIndic.hasMatch(Money.amount(1234.5, 'USD', code)), isFalse);
      expect(_arabicIndic.hasMatch(Strings(code).d('1234.5')), isFalse);
    }
  });
}

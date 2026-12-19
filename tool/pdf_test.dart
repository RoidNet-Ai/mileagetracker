import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/core/l10n/strings.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:mileagetracker/report/export.dart';
import 'package:mileagetracker/report/logbook.dart';

/// Writes the real report files, so they can be opened and looked at rather
/// than reasoned about:
///
///   flutter test tool/pdf_test.dart
///
/// The pages land in test/shots/pdf/. The trips are the same sample the
/// screen frames are drawn from, so a page can be held against the preview.

List<Trip> _sampleTrips() {
  // The meter runs: each journey starts where the one before it ended, so the
  // journeys' own distances add up to the span their odometer pair covers. A
  // sample with gaps between the starts would print journeys that cover more
  // ground than the meter moved, which is the impossibility the harness now
  // asserts against.
  var running = 25600.0;

  Trip t(
    int id,
    int dayOffset,
    int hour,
    double km,
    String client,
    Purpose purpose,
    String category, {
    bool photo = false,
  }) {
    final miles = km / kmPerMile;
    final start = running;
    final end = start + miles;
    running = end;
    return Trip(
      id: 't$id',
      vehicleId: 'v1',
      purpose: purpose,
      categoryId: category,
      countryCode: 'US',
      startAt: DateTime(2026, 12, 14 + dayOffset, hour, 15),
      endAt: DateTime(2026, 12, 14 + dayOffset, hour, 52),
      // A US driver types miles into a field marked mi, so the sample does the
      // same: the numbers are miles and the odometer pair is in miles.
      distance: miles,
      unit: unitMiles,
      client: client,
      photoPath: photo ? '/tmp/odo.jpg' : null,
      startOdometer: start,
      endOdometer: end,
    );
  }

  return [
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
}

/// The arithmetic a page prints has to hold for every page the harness writes,
/// or the build fails rather than the page reaching anyone:
///   * the journeys add up to the span their own odometer pair covers, so no
///     page can claim more ground than the meter moved;
///   * the purposes add up to the total;
///   * the business-use percentage is the work-related distance over the
///     period's own distance, and the work distance is the business journeys'
///     distance (when nothing is flagged as outside the period).
void expectPageArithmetic({
  required List<Trip> trips,
  required PeriodReading? reading,
  required String countryCode,
}) {
  final ordered = [...trips]..sort((a, b) => a.startAt.compareTo(b.startAt));
  // A journey the page flags as outside the period is not part of the record
  // the period's figures describe, so the span is measured over the rest.
  final reported = reading == null
      ? ordered
      : ordered.where((t) => !journeyOutsidePeriod(t, reading)).toList();
  final paired = reported
      .where((t) => t.startOdometer != null && t.endOdometer != null)
      .toList();
  final totalKm = reported.fold<double>(0, (sum, t) => sum + t.effectiveKm);

  if (paired.isNotEmpty) {
    final unitFactor = paired.first.unit == unitMiles ? kmPerMile : 1.0;
    final spanKm =
        (paired.last.endOdometer! - paired.first.startOdometer!) * unitFactor;
    expect(
      totalKm,
      closeTo(spanKm, 0.5),
      reason: 'the journeys must add up to the odometer span they sit in',
    );
  }

  final byPurpose = <Purpose, double>{for (final p in Purpose.values) p: 0.0};
  for (final t in reported) {
    byPurpose[t.purpose] = byPurpose[t.purpose]! + t.effectiveKm;
  }
  expect(
    byPurpose.values.fold<double>(0, (a, b) => a + b),
    closeTo(totalKm, 0.001),
    reason: 'the purposes must add up to the total',
  );

  if (reading != null) {
    final use = periodUse(
      trips: ordered,
      countryCode: countryCode,
      reading: reading,
    );
    expect(use.totalKm, closeTo(reading.distanceKm, 0.001));
    expect(
      use.businessUsePct,
      closeTo(use.totalKm <= 0 ? 0 : use.workKm / use.totalKm * 100, 0.001),
      reason: 'the printed percentage must be work distance over the period',
    );
    if (use.outsidePeriodJourneys == 0) {
      expect(
        use.workKm,
        closeTo(byPurpose[Purpose.business]!, 0.5),
        reason: 'the printed work distance must be the business journeys',
      );
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory out;
  late AppController controller;

  setUp(() async {
    out = Directory('test/shots/pdf');
    await out.create(recursive: true);

    // path_provider, so the builder can write its file where a real phone
    // would. Without this the plugin channel is missing and the export throws.
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => out.path);

    final dir = await Directory.systemTemp.createTemp('mileage_pdf');
    final store = await AppStore.open(dir);
    await store.replace(AppData(
      trips: _sampleTrips(),
      vehicles: const [
        Vehicle(id: 'v1', name: 'Transit Van', plate: '34 ABC 118', countryCode: 'US'),
      ],
      categories: Category.defaults,
      settings: const AppSettings(language: 'en', defaultVehicleId: 'v1'),
    ));
    controller = AppController(store);
  });

  // Canada asks for the odometer at the two boundaries of the fiscal period.
  // Two pages are written: one where the person recorded the readings, and one
  // where they did not, so both sentences can be read off the file.
  for (final recorded in const [true, false]) {
    test('writes the Canada page, readings ${recorded ? 'recorded' : 'missing'}',
        () async {
      final caStore = await AppStore.open(
        await Directory.systemTemp.createTemp('mileage_ca'),
      );
      final trips = [
        for (final t in _sampleTrips())
          Trip(
            id: t.id,
            vehicleId: t.vehicleId,
            purpose: t.purpose,
            categoryId: t.categoryId,
            countryCode: 'CA',
            startAt: t.startAt,
            endAt: t.endAt,
            // Canada reads kilometres, so the same journeys are recorded in
            // kilometres here: one record, one unit.
            distance: t.effectiveDistance * kmPerMile,
            unit: unitKm,
            client: t.client,
            startOdometer: (t.startOdometer ?? 0) * kmPerMile,
            endOdometer: (t.endOdometer ?? 0) * kmPerMile,
          ),
      ];
      await caStore.replace(AppData(
        trips: trips,
        vehicles: const [
          Vehicle(id: 'v1', name: 'Transit Van', countryCode: 'CA'),
        ],
        categories: Category.defaults,
        settings: const AppSettings(language: 'en', defaultVehicleId: 'v1'),
        periodReadings: recorded
            ? [
                // The readings cover the journeys above, so the page's own
                // figures are about the same record: 25,000 at the start of
                // the year to 26,200 at its end, with the trips at 25,600.
                PeriodReading(
                  id: 'p1',
                  vehicleId: 'v1',
                  start: DateTime(2026, 1, 1),
                  startOdometer: 40000.0,
                  end: DateTime(2026, 12, 31),
                  endOdometer: 42000.0,
                ),
              ]
            : const [],
      ));
      final ca = AppController(caStore);
      final builder = ReportBuilder(ca);
      final from = DateTime(2026, 12, 1);
      final to = DateTime(2026, 12, 18);
      final selected = builder.select(from: from, to: to);
      expectPageArithmetic(
        trips: selected,
        reading: recorded ? ca.periodReadings.first : null,
        countryCode: 'CA',
      );

      final boundary = builder.boundaryReadings(selected, from, to);
      expect(boundary.recorded.length, recorded ? 1 : 0);
      expect(boundary.missing.length, recorded ? 0 : 1);

      final pdf = await builder.pdf(
        trips: selected,
        from: from,
        to: to,
        arabic: false,
        s: Strings('en'),
      );
      final saved = File(
          'test/shots/pdf/report_ca_${recorded ? 'recorded' : 'missing'}.pdf');
      await saved.writeAsBytes(await File(pdf.path).readAsBytes(), flush: true);
      expect(await saved.length(), greaterThan(4000));

      // The same page in Arabic, where the new lines have to sit right to
      // left without swallowing the space before a date.
      if (recorded) {
        final ar = await builder.pdf(
          trips: selected,
          from: from,
          to: to,
          arabic: true,
          s: Strings('ar'),
        );
        final savedAr = File('test/shots/pdf/report_ca_ar.pdf');
        await savedAr.writeAsBytes(await File(ar.path).readAsBytes(), flush: true);
        expect(await savedAr.length(), greaterThan(4000));
      }
    });
  }

  for (final code in const ['en', 'ar', 'tr', 'de']) {
    test('writes the $code report', () async {
      final s = Strings(code);
      final builder = ReportBuilder(controller);
      final from = DateTime(2026, 12, 1);
      final to = DateTime(2026, 12, 18);
      final trips = builder.select(from: from, to: to);

      expect(trips.length, 9, reason: 'the sample the frames are drawn from');
      expectPageArithmetic(
        trips: trips,
        reading: controller.periodReadings.firstOrNull,
        countryCode: 'US',
      );

      final pdf = await builder.pdf(
        trips: trips,
        from: from,
        to: to,
        arabic: code == 'ar',
        s: s,
      );
      final saved = File('test/shots/pdf/report_$code.pdf');
      await saved.writeAsBytes(await File(pdf.path).readAsBytes(), flush: true);

      final bytes = await saved.length();
      expect(bytes, greaterThan(4000), reason: 'a real page, not an empty file');

      final csv = await builder.csv(trips: trips, from: from, to: to);
      final savedCsv = File('test/shots/pdf/report_$code.csv');
      await savedCsv.writeAsBytes(await File(csv.path).readAsBytes(), flush: true);
      expect(await savedCsv.length(), greaterThan(200));
    });
  }

  // The Australian page, with the logbook period recorded and one journey
  // deliberately missing the details the ATO asks for, so the page can be
  // looked at: it has to print the period, the work distance, the percentage
  // and the count of incomplete journeys without running off the sheet.
  test('writes the Australian logbook page', () async {
    final store = await AppStore.open(
      await Directory.systemTemp.createTemp('mileage_au'),
    );
    // A logbook period of 88,410 to 92,160 km over July to September, and nine
    // journeys inside it whose odometer pairs each match their own distance.
    // The second journey is deliberately the one with a hole in it.
    var meter = 88600.0;
    final trips = <Trip>[
      for (var i = 0; i < 9; i++)
        () {
          final start = meter;
          final end = start + 30 + i;
          meter = end;
          return Trip(
            id: 'a$i',
            vehicleId: 'v1',
            purpose: i == 4 ? Purpose.personal : Purpose.business,
            categoryId: i == 4 ? 'personal' : 'delivery',
            countryCode: 'AU',
            startAt: DateTime(2026, 8, 3 + i, 8 + i),
            endAt: DateTime(2026, 8, 3 + i, 9 + i),
            startOdometer: start,
            endOdometer: end,
            unit: unitKm,
            client: 'Northwind',
            toAddress: i == 1 ? '' : 'Northwind depot',
            note: i == 1 ? '' : 'Delivered the order',
          );
        }(),
    ];
    await store.replace(AppData(
      trips: trips,
      vehicles: const [
        Vehicle(id: 'v1', name: 'Hilux', countryCode: 'AU'),
      ],
      categories: Category.defaults,
      settings: const AppSettings(language: 'en', defaultVehicleId: 'v1'),
      periodReadings: [
        PeriodReading(
          id: 'p1',
          vehicleId: 'v1',
          start: DateTime(2026, 7, 1),
          startOdometer: 88410,
          end: DateTime(2026, 9, 30),
          endOdometer: 92160,
        ),
      ],
    ));
    final builder = ReportBuilder(AppController(store));
    final from = DateTime(2026, 7, 1);
    final to = DateTime(2026, 9, 30);
    final selected = builder.select(from: from, to: to);
    expectPageArithmetic(
      trips: selected,
      reading: AppController(store).periodReadings.first,
      countryCode: 'AU',
    );
    final pdf = await builder.pdf(
      trips: selected,
      from: from,
      to: to,
      arabic: false,
      s: Strings('en'),
    );
    final saved = File('test/shots/pdf/report_au_logbook.pdf');
    await saved.writeAsBytes(await File(pdf.path).readAsBytes(), flush: true);
    expect(await saved.length(), greaterThan(4000));

    final csv = await builder.csv(trips: selected, from: from, to: to);
    final savedCsv = File('test/shots/pdf/report_au_logbook.csv');
    await savedCsv.writeAsBytes(await File(csv.path).readAsBytes(), flush: true);
    expect(await savedCsv.length(), greaterThan(200));
  });

  // The same page with a journey that does not belong to the period, by date
  // and by its meter reading, so the flag the app prints can be looked at.
  test('writes the Australian page with a journey outside the period',
      () async {
    final store = await AppStore.open(
      await Directory.systemTemp.createTemp('mileage_au_outside'),
    );
    await store.replace(AppData(
      trips: [
        for (var i = 0; i < 4; i++)
          Trip(
            id: 'b$i',
            vehicleId: 'v1',
            purpose: Purpose.business,
            categoryId: 'delivery',
            countryCode: 'AU',
            startAt: DateTime(2026, 8, 3 + i, 8),
            endAt: DateTime(2026, 8, 3 + i, 9),
            startOdometer: 88600.0 + i * 30,
            endOdometer: 88600.0 + i * 30 + 30,
            unit: unitKm,
            client: 'Northwind',
            toAddress: 'Northwind depot',
            note: 'Delivered the order',
          ),
        // Logged from a different vehicle's meter, and dated after the period.
        Trip(
          id: 'x1',
          vehicleId: 'v1',
          purpose: Purpose.business,
          categoryId: 'delivery',
          countryCode: 'AU',
          startAt: DateTime(2026, 11, 2, 8),
          endAt: DateTime(2026, 11, 2, 9),
          startOdometer: 41260.0,
          endOdometer: 41290.0,
          unit: unitKm,
          client: 'Northwind',
          toAddress: 'Northwind depot',
          note: 'Delivered the order',
        ),
      ],
      vehicles: const [
        Vehicle(id: 'v1', name: 'Hilux', countryCode: 'AU'),
      ],
      categories: Category.defaults,
      settings: const AppSettings(language: 'en', defaultVehicleId: 'v1'),
      periodReadings: [
        PeriodReading(
          id: 'p1',
          vehicleId: 'v1',
          start: DateTime(2026, 7, 1),
          startOdometer: 88410,
          end: DateTime(2026, 9, 30),
          endOdometer: 92160,
        ),
      ],
    ));
    final builder = ReportBuilder(AppController(store));
    final from = DateTime(2026, 7, 1);
    final to = DateTime(2026, 11, 30);
    final selected = builder.select(from: from, to: to);
    expectPageArithmetic(
      trips: selected,
      reading: AppController(store).periodReadings.first,
      countryCode: 'AU',
    );
    final pdf = await builder.pdf(
      trips: selected,
      from: from,
      to: to,
      arabic: false,
      s: Strings('en'),
    );
    final saved = File('test/shots/pdf/report_au_outside.pdf');
    await saved.writeAsBytes(await File(pdf.path).readAsBytes(), flush: true);
    expect(await saved.length(), greaterThan(4000));
  });
}

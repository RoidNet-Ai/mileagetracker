import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/core/l10n/strings.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:mileagetracker/report/export.dart';

/// Writes the real report files, so they can be opened and looked at rather
/// than reasoned about:
///
///   flutter test tool/pdf_test.dart
///
/// The pages land in test/shots/pdf/. The trips are the same sample the
/// screen frames are drawn from, so a page can be held against the preview.

List<Trip> _sampleTrips() {
  Trip t(
    int id,
    int dayOffset,
    int hour,
    double km,
    String client,
    Purpose purpose,
    String category, {
    bool photo = false,
  }) =>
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
        // Readings as a driver would enter them, so the page can print the
        // odometer the period opens and closes on.
        startOdometer: 41230 + id * 30,
        endOdometer: 41230 + id * 30 + (km / 1.609344),
      );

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
            distanceKm: t.distanceKm,
            client: t.client,
            startOdometer: t.startOdometer,
            endOdometer: t.endOdometer,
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
                PeriodReading(
                  id: 'p1',
                  vehicleId: 'v1',
                  start: DateTime(2026, 1, 1),
                  startOdometer: 38410.0,
                  end: DateTime(2026, 12, 31),
                  endOdometer: 48966.4,
                ),
              ]
            : const [],
      ));
      final ca = AppController(caStore);
      final builder = ReportBuilder(ca);
      final from = DateTime(2026, 12, 1);
      final to = DateTime(2026, 12, 18);
      final selected = builder.select(from: from, to: to);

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
    final sample = _sampleTrips();
    final trips = <Trip>[
      for (var i = 0; i < sample.length; i++)
        Trip(
          id: sample[i].id,
          vehicleId: 'v1',
          purpose: sample[i].purpose,
          categoryId: sample[i].categoryId,
          countryCode: 'AU',
          startAt: sample[i].startAt,
          endAt: sample[i].endAt,
          distanceKm: sample[i].distanceKm,
          client: sample[i].client,
          startOdometer: sample[i].startOdometer,
          endOdometer: sample[i].endOdometer,
          // The second journey is the one with a hole in it.
          toAddress: i == 1 ? '' : 'Northwind depot',
          note: i == 1 ? '' : 'Delivered the order',
        ),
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
          end: DateTime(2026, 12, 31),
          endOdometer: 92160,
        ),
      ],
    ));
    final builder = ReportBuilder(AppController(store));
    final from = DateTime(2026, 12, 1);
    final to = DateTime(2026, 12, 18);
    final selected = builder.select(from: from, to: to);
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
}

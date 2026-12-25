import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/models.dart';
import '../core/format.dart';
import '../core/l10n/strings.dart';
import '../core/util/money.dart';
import '../data/providers.dart';
import '../rates/rate_data.dart';
import 'logbook.dart';

/// A date or a time as a file writes it: a fixed pattern in Latin digits.
///
/// `en` here is not a language choice. These patterns carry no word of any
/// language, only digits, a dash and a colon, so passing the app's language
/// would add nothing and could hand Arabic-Indic digits to a column a
/// spreadsheet has to read. The one place digits are made Latin is
/// lib/core/format.dart, and this is a call into it.
String _plain(DateTime d, String pattern) =>
    formatDate(d, 'en', pattern: pattern);

/// A report is a plain file on the phone: nothing is uploaded, nothing needs an
/// account, and the numbers on it are the numbers the app computed.
class ReportBuilder {
  ReportBuilder(this.controller);
  final AppController controller;

  List<Trip> select({required DateTime from, required DateTime to, String? client}) {
    final start = DateTime(from.year, from.month, from.day);
    final end = DateTime(to.year, to.month, to.day, 23, 59, 59);
    return controller.trips
        .where((t) => !t.running)
        .where((t) => !t.startAt.isBefore(start) && !t.startAt.isAfter(end))
        .where((t) => client == null || client.isEmpty || t.client == client)
        .toList()
      ..sort((a, b) => a.startAt.compareTo(b.startAt));
  }

  /// What the category is called in the language the report is written in,
  /// which is what a person reading the export needs. The id is written in the
  /// column beside it for anything that reads the file by machine.
  String _categoryLabel(Trip t) {
    final cat = controller.categories.where((c) => c.id == t.categoryId).firstOrNull;
    if (cat == null) return t.categoryId;
    final custom = cat.customName;
    if (custom != null && custom.isNotEmpty) return custom;
    return Strings(controller.settings.language).t(cat.nameKey ?? 'catOtherBusiness');
  }

  /// The unit a trip was recorded in, which is the unit its numbers are in.
  /// Latin, so the column stays sortable in any locale.
  String _tripUnit(Trip t) => t.unit;

  /// The unit the page shows: the word the app's own screens use, which in
  /// Arabic is a word and not an abbreviation.

  String _reading(double? value) =>
      value == null ? '-' : Money.number(value, 'en');

  /// A reading for a spreadsheet cell: no thousands separator, so the column
  /// stays a number a spreadsheet can sort and add, whatever the locale.
  String _cellReading(double? value) {
    if (value == null) return '';
    return value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(1);
  }

  /// The first odometer reading logged inside the chosen range, and the trip
  /// it belongs to, so the page can say when it was taken.
  ///
  /// A journey that falls outside the period its vehicle's meter covers is
  /// skipped: it cannot set either edge of the range, or the page would print
  /// a log whose last reading is smaller than its first. The page says when it
  /// has left one out, so nothing disappears silently.
  Trip? _firstReadingTrip(List<Trip> trips) {
    final ordered = [...trips]..sort((a, b) => a.startAt.compareTo(b.startAt));
    for (final t in ordered) {
      if (t.startOdometer == null || _outside(t)) continue;
      return t;
    }
    return null;
  }

  Trip? _lastReadingTrip(List<Trip> trips) {
    final ordered = [...trips]..sort((a, b) => a.startAt.compareTo(b.startAt));
    for (final t in ordered.reversed) {
      if (t.endOdometer == null || _outside(t)) continue;
      return t;
    }
    return null;
  }

  /// The first and last readings the page may use as the range's edges, taken
  /// only from journeys that sit inside the period their vehicle's meter
  /// covers, and how many journeys were left out for that reason.
  ///
  /// Public so a test can hold the page to it: an excluded journey must never
  /// set an edge, or the page prints a log that runs backwards.
  ({
    double? first,
    String firstDate,
    double? last,
    String lastDate,
    int excluded,
  }) readingEdges(List<Trip> trips, DateTime from, DateTime to) {
    _reportFrom = from;
    _reportTo = to;
    final first = _firstReadingTrip(trips);
    final last = _lastReadingTrip(trips);
    return (
      first: first?.startOdometer,
      firstDate:
          first == null ? '-' : _plain(first.startAt, 'yyyy-MM-dd'),
      last: last?.endOdometer,
      lastDate:
          last == null ? '-' : _plain(last.startAt, 'yyyy-MM-dd'),
      excluded: trips.where(_outside).length,
    );
  }

  /// Whether any journey in the range carries an odometer reading at all, so
  /// the edge line still prints when every journey was left out.
  bool _anyReading(List<Trip> trips) =>
      trips.any((t) => t.startOdometer != null || t.endOdometer != null);

  double? _firstReading(List<Trip> trips) => _firstReadingTrip(trips)?.startOdometer;

  double? _lastReading(List<Trip> trips) => _lastReadingTrip(trips)?.endOdometer;

  String _readingDate(List<Trip> trips, {required bool first}) {
    final t = first ? _firstReadingTrip(trips) : _lastReadingTrip(trips);
    return t == null ? '-' : _plain(t.startAt, 'yyyy-MM-dd');
  }

  /// The odometer at the period's two boundaries, per vehicle in the range,
  /// and the vehicles that have none recorded. The page and the drawn sheet
  /// both read from here, so they cannot disagree about what was recorded.
  ({List<(String, PeriodReading)> recorded, List<String> missing})
      boundaryReadings(List<Trip> trips, DateTime from, DateTime to) {
    // The vehicles in the range, plus the vehicles whose own country asks for
    // the readings whether or not a trip exists yet.
    final ids = <String>{
      for (final t in trips) t.vehicleId,
      for (final v in periodVehicles(trips)) v.id,
    }.toList();
    final recorded = <(String, PeriodReading)>[];
    final missing = <String>[];
    for (final id in ids) {
      final name = controller.vehicles
              .where((v) => v.id == id)
              .map((v) => v.name)
              .firstOrNull ??
          '';
      final r = controller.periodReadingFor(id, from, to);
      if (r == null) {
        missing.add(name);
      } else {
        recorded.add((name, r));
      }
    }
    return (recorded: recorded, missing: missing);
  }

  String _unitWord(String countryCode, Strings s, double value) =>
      s.unitFor(value, miles: controller.showMiles(countryCode));

  /// Whether this journey falls outside the period recorded for its vehicle
  /// in the range being reported.
  bool _outside(Trip t) {
    final r = controller.periodReadingFor(t.vehicleId, _reportFrom, _reportTo);
    return r != null && journeyOutsidePeriod(t, r);
  }

  /// The range being reported, kept so a helper can find a vehicle's period
  /// reading without threading it through every call.
  DateTime _reportFrom = DateTime(2000);
  DateTime _reportTo = DateTime(2100);

  /// The unit word for a stored unit, so a page prints the unit the number was
  /// recorded in even if the reader has since switched their display unit.
  String _unitWordFor(String unit, Strings s, double value) =>
      s.unitFor(value, miles: unit == unitMiles);

  String _distance(Trip t) => t.effectiveDistance.toStringAsFixed(1);

  /// RFC 4180 quoting, so a client name with a comma does not shift a column.
  String _csvCell(String value) {
    if (value.contains(RegExp('[",\n\r]'))) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  /// The vehicles a report must carry period records for, chosen by the
  /// jurisdiction the record belongs to: a Canadian vehicle for the CRA's two
  /// odometer readings, an Australian one for the ATO logbook period. A trip
  /// in either country pulls its own vehicle in as well, so a log with no
  /// trips still has somewhere to record the meter.
  List<Vehicle> periodVehicles(List<Trip> trips) => periodReadingVehicles(
        vehicles: controller.vehicles,
        trips: trips,
        countries: const {'CA', 'AU'},
      );

  /// The rows of the spreadsheet: one line per journey, then the period record
  /// for each vehicle the country rules apply to.
  ///
  /// A journey line carries the destination, the reason and the odometer pair,
  /// because that is what the ATO logbook reads; the period block carries the
  /// two boundary readings, the work-related distance and the percentage,
  /// because that is what both the CRA record and the logbook read.
  List<List<String>> csvRows({
    required List<Trip> trips,
    required DateTime from,
    required DateTime to,
  }) {
    final rows = <List<String>>[
      [
        'Date',
        'Start',
        'End',
        'Vehicle',
        'Country',
        'Purpose',
        // The label first, because this file is read by a person filing a
        // return; the id stays beside it, because a machine reading the file
        // still needs the stable key.
        'Category',
        'Category id',
        'Client',
        'Destination',
        'Reason',
        'Distance',
        'Unit',
        'Distance (km)',
        'Odometer start',
        'Odometer end',
        'Rate period',
        'Amount',
        'Currency',
        'Odometer photo',
        'Note',
      ],
    ];
    for (final t in trips) {
      final q = controller.quoteFor(t);
      final vehicle = controller.vehicles
          .where((v) => v.id == t.vehicleId)
          .map((v) => v.name)
          .firstOrNull;
      rows.add([
        _plain(t.startAt, 'yyyy-MM-dd'),
        _plain(t.startAt, 'HH:mm'),
        t.endAt == null ? '' : _plain(t.endAt!, 'HH:mm'),
        vehicle ?? '',
        t.countryCode,
        t.purpose.name,
        _categoryLabel(t),
        t.categoryId,
        t.client,
        t.toAddress,
        t.note,
        _distance(t),
        _tripUnit(t),
        t.effectiveKm.toStringAsFixed(1),
        _cellReading(t.startOdometer),
        _cellReading(t.endOdometer),
        q.period?.label ?? '',
        q.claimable ? q.amount.toStringAsFixed(2) : '',
        q.claimable ? q.currency : '',
        t.photoPath == null ? '' : 'yes',
        t.note,
      ]);
    }

    for (final v in periodVehicles(trips)) {
      final reading = controller.periodReadingFor(v.id, from, to);
      final use = periodUse(
        trips: trips.where((t) => t.vehicleId == v.id).toList(growable: false),
        countryCode: v.countryCode,
        reading: reading,
      );
      rows.add(<String>[]);
      rows.add(['Period record', v.name]);
      rows.add([
        'Period start',
        reading == null ? '' : _plain(reading.start, 'yyyy-MM-dd'),
        reading == null ? 'not recorded' : _cellReading(reading.startOdometer),
      ]);
      rows.add([
        'Period end',
        reading == null ? '' : _plain(reading.end, 'yyyy-MM-dd'),
        reading == null ? 'not recorded' : _cellReading(reading.endOdometer),
      ]);
      rows.add([
        'Period distance (km)',
        use.fromMeter ? use.totalKm.toStringAsFixed(1) : '',
      ]);
      rows.add(['Work-related distance (km)', use.workKm.toStringAsFixed(1)]);
      rows.add([
        'Business use %',
        use.totalKm <= 0 ? '' : use.businessUsePct.toStringAsFixed(1),
      ]);
      rows.add(['Journeys outside the period', '${use.outsidePeriodJourneys}']);
      if (v.countryCode == 'AU') {
        rows.add(['Logbook journeys', '${use.journeys}']);
        rows.add([
          'Logbook journeys missing a detail',
          '${use.incompleteJourneys}',
        ]);
      }
    }
    return rows;
  }

  Future<File> csv({
    required List<Trip> trips,
    required DateTime from,
    required DateTime to,
    String? client,
  }) async {
    final rows = csvRows(trips: trips, from: from, to: to);

    final buffer = StringBuffer();
    for (final row in rows) {
      buffer.writeln(row.map(_csvCell).join(','));
    }
    final totals = controller.totalsByCurrency(trips);
    buffer.writeln();
    for (final entry in totals.entries) {
      buffer.writeln('Total,${entry.value.toStringAsFixed(2)},${entry.key}');
    }

    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory(p.join(dir.path, 'reports'));
    await folder.create(recursive: true);
    final name =
        'mileage_${_plain(from, 'yyyyMMdd')}_${_plain(to, 'yyyyMMdd')}.csv';
    final file = File(p.join(folder.path, name));
    // A byte order mark, so a spreadsheet opens Arabic and Turkish names as
    // UTF-8 rather than guessing a legacy code page.
    await file.writeAsString('\uFEFF$buffer', flush: true);
    return file;
  }

  Future<File> pdf({
    required List<Trip> trips,
    required DateTime from,
    required DateTime to,
    String? client,
    required bool arabic,
    required Strings s,
  }) async {
    // The file writes its own values: no direction marks, which would print
    // as empty boxes on the page.
    final f = s.forFile;
    final regular = pw.Font.ttf(
      await rootBundle.load(
        arabic
            ? 'assets/fonts/almarai/Almarai-Regular.ttf'
            : 'assets/fonts/noto/NotoSans-Regular.ttf',
      ),
    );
    final boldFont = pw.Font.ttf(
      await rootBundle.load(
        arabic
            ? 'assets/fonts/almarai/Almarai-Bold.ttf'
            : 'assets/fonts/noto/NotoSans-Bold.ttf',
      ),
    );
    final direction = arabic ? pw.TextDirection.rtl : pw.TextDirection.ltr;

    // A line of the page that mixes Arabic words with Latin dates or
    // amounts. Each run keeps its own direction, because the pdf engine's own
    // bidi turns "2026-12-01" into "01-12-2026" inside an Arabic sentence.
    // The runs go in in reading order: a row on a right-to-left page lays its
    // children out from the right, so nothing here is reversed by hand. A
    // Latin run that carries an Arabic word is split, or the word comes out
    // back to front inside it.
    List<pw.Widget> runs(
      List<(String, bool)> parts, {
      double size = 9,
      PdfColor color = PdfColors.black,
      bool bold = false,
    }) {
      final children = [
        for (final (text, ltr) in parts)
          pw.Text(
            text,
            style: pw.TextStyle(
              font: bold ? boldFont : regular,
              fontSize: size,
              color: color,
            ),
            textDirection: ltr ? pw.TextDirection.ltr : direction,
          ),
      ];
      return children;
    }

    final range = _isoRange(from, to);
    _reportFrom = from;
    _reportTo = to;

    // The odometer at the fiscal period's own boundaries, when the person
    // recorded it. This is a different fact from the first and last reading
    // logged inside the range, and the page never substitutes one for the
    // other: Canada's tax office asks for the reading at the start and end of
    // the period, and no date filter can produce it.
    final boundary = boundaryReadings(trips, from, to);
    final recordedReadings = boundary.recorded;
    final missingReadings = boundary.missing;
    final coversCanada = _countriesIn(trips).contains('CA');
    final coversAustralia = _countriesIn(trips).contains('AU');
    final excludedFromEdges = trips.where(_outside).length;
    final doc = pw.Document();
    final totals = controller.totalsByCurrency(trips);
    final km = controller.distanceKmOf(trips);
    final miles = controller.rangeUsesMiles(trips);
    final distance =
        trips.isEmpty ? 0.0 : controller.distanceIn(km, trips.first.countryCode);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        textDirection: direction,
        theme: pw.ThemeData.withFont(base: regular, bold: boldFont),
        header: (context) => pw.Container(
          alignment: arabic ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
          margin: const pw.EdgeInsets.only(bottom: 12),
          child: _edge(
            arabic,
            runs(
              [('${f.t('mileageLog')} ', false), (' $range', true)],
              size: 11,
              color: PdfColors.grey700,
            ),
          ),
        ),
        build: (context) => [
          pw.Text(
            f.t('mileageReport'),
            style: pw.TextStyle(font: boldFont, fontSize: 22),
          ),
          pw.SizedBox(height: 4),
          _edge(
            arabic,
            runs(
              [
                (f.trips(trips.length), false),
                ('  ·  ', false),
                ('${Money.number(distance, f.code)} ', true),
                (' ${f.unitFor(distance, miles: miles)}', false),
                ('  ·  ', false),
                (
                  totals.entries
                      .map((e) => _amount(e.value, e.key, f))
                      .join('  ·  '),
                  true
                ),
              ],
              size: 11,
              color: PdfColors.grey800,
            ),
          ),
          if (client != null && client.isNotEmpty)
            pw.Text('${f.t('client')}: $client',
                style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey800)),
          pw.SizedBox(height: 14),
          pw.Table(
            border: pw.TableBorder(
              horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
              bottom: pw.BorderSide(color: PdfColors.grey500, width: 0.8),
            ),
            columnWidths: const {
              0: pw.FlexColumnWidth(2.2),
              1: pw.FlexColumnWidth(3),
              2: pw.FlexColumnWidth(2),
              3: pw.FlexColumnWidth(2),
              4: pw.FlexColumnWidth(2),
              5: pw.FlexColumnWidth(2),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: _order(arabic, [
                  _cell(f.t('date'), boldFont),
                  _cell(f.t('vehicle'), boldFont),
                  _cell(f.t('purpose'), boldFont),
                  _cell(f.t('client'), boldFont),
                  _cell(f.t('distance'), boldFont, align: pw.Alignment.centerRight),
                  _cell(f.t('amount'), boldFont, align: pw.Alignment.centerRight),
                ]),
              ),
              for (final t in trips)
                pw.TableRow(
                  children: _order(arabic, [
                    _cell(_plain(t.startAt, 'yyyy-MM-dd HH:mm'), regular),
                    _cell(
                      controller.vehicles
                              .where((v) => v.id == t.vehicleId)
                              .map((v) => v.name)
                              .firstOrNull ??
                          '',
                      regular,
                    ),
                    _cell(f.purposeLabel(t.purpose.name), regular),
                    _cell(t.client, regular),
                    _cell(
                      // A plain space between the number and the unit. An
                      // isolate here would keep the space in place, but the
                      // PDF font has no glyph for the isolate marks and they
                      // print as boxes, which is worse than a tight gap.
                      '${Money.number(t.effectiveDistance, f.code)} \u00A0'
                      '${_unitWordFor(t.unit, f, t.effectiveDistance)}',
                      regular,
                      align: pw.Alignment.centerRight,
                    ),
                    _cell(
                      controller.quoteFor(t).claimable
                          ? _amount(
                              controller.quoteFor(t).amount,
                              controller.quoteFor(t).currency,
                              f,
                            )
                          : '-',
                      regular,
                      align: pw.Alignment.centerRight,
                    ),
                  ]),
                ),
            ],
          ),
          if (_anyReading(trips)) ...[
            pw.SizedBox(height: 14),
            // The odometer readings that actually fall inside the chosen
            // range, with their dates. These are not the readings at the
            // fiscal period's boundaries: the app does not ask for those yet,
            // so the page says exactly what it has instead.
            _edge(
              arabic,
              runs(
                [
                  ('${f.t('firstReading')} ', false),
                  // One run for the number and its date: a space between two
                  // Latin runs in an Arabic line is a boundary, and it is
                  // absorbed there, so the two would touch.
                  ('${_reading(_firstReading(trips))} (${_readingDate(trips, first: true)})', true),
                  ('   ·   ', false),
                  ('${f.t('lastReading')} ', false),
                  ('${_reading(_lastReading(trips))} (${_readingDate(trips, first: false)})', true),
                ],
                size: 9,
                color: PdfColors.grey800,
              ),
            ),
            // On its own line: joined to the two readings it ran past the
            // right margin on a page with three of them.
            if (excludedFromEdges > 0) ...[
              pw.SizedBox(height: 3),
              _edge(
                arabic,
                runs(
                  [(f.t('outsideNotCounted'), false)],
                  size: 8.5,
                  color: PdfColors.grey700,
                ),
              ),
            ],
          ],
          for (final (name, r) in recordedReadings) ...[
            pw.SizedBox(height: 10),
            _edge(
              arabic,
              runs(
                [
                  ('${f.t('periodStartReading')} ', false),
                  if (recordedReadings.length > 1 && name.isNotEmpty)
                    ('$name  ', false),
                  ('${_reading(r.startOdometer)} '
                      '(${_plain(r.start, 'yyyy-MM-dd')})', true),
                ],
                size: 9,
                color: PdfColors.grey800,
              ),
            ),
            pw.SizedBox(height: 3),
            _edge(
              arabic,
              runs(
                [
                  ('${f.t('periodEndReading')} ', false),
                  if (recordedReadings.length > 1 && name.isNotEmpty)
                    ('$name  ', false),
                  ('${_reading(r.endOdometer)} '
                      '(${_plain(r.end, 'yyyy-MM-dd')})', true),
                ],
                size: 9,
                color: PdfColors.grey800,
              ),
            ),
            pw.SizedBox(height: 3),
            _edge(
              arabic,
              runs(
                [
                  ('${f.t('periodDistance')} ', false),
                  // The number keeps its own direction and the unit is the
                  // word this language uses, so an Arabic page does not print
                  // a Latin "km" in the middle of an Arabic sentence.
                  ('${_reading(r.distance)} ', true),
                  // The meter's own distance in the unit it was read in: a
                  // reading kept in miles is printed in miles, and the
                  // percentage beside it is in kilometres where it is computed.
                  (' ${_unitWordFor(r.unit, f, r.distance)}', false),
                ],
                size: 9,
                color: PdfColors.grey800,
              ),
            ),
          ],
          // What the period's distance is made of: the part claimed for work
          // and the share it represents. The CRA record and the ATO logbook
          // both read those two numbers off the same meter.
          for (final (pieces, color) in _periodUseLines(
            f: f,
            trips: trips,
            readings: recordedReadings,
          )) ...[
            pw.SizedBox(height: 3),
            _edge(arabic, runs(pieces, size: 9, color: color)),
          ],
          // The ATO logbook reads a page of journeys, not a page of totals:
          // date, the odometer pair, the kilometres, the destination and the
          // reason of each work journey, which is exactly what the form asks
          // for and what this section prints.
          if (coversAustralia) ...[
            pw.SizedBox(height: 12),
            _edge(
              arabic,
              runs(
                [(f.t('logbookJourneys'), true)],
                size: 10,
                color: PdfColors.grey800,
                bold: true,
              ),
            ),
            for (final t in trips.where((t) => AtoLogbook.isWorkJourney(t.purpose))) ...[
              pw.SizedBox(height: 3),
              _edge(
                arabic,
                runs(
                  [
                    ('${_plain(t.startAt, 'yyyy-MM-dd HH:mm')}  ', true),
                    ('${_cellReading(t.startOdometer)} - ${_cellReading(t.endOdometer)}  ', true),
                    ('${Money.number(t.effectiveDistance, f.code)} '
                        '${_unitWordFor(t.unit, f, t.effectiveDistance)}  ', true),
                    ('${t.toAddress.isEmpty ? f.t('notRecorded') : t.toAddress}  ', false),
                    (t.note.isEmpty ? f.t('notRecorded') : t.note, false),
                    if (_outside(t))
                      ('  ·  ${f.t('outsidePeriod')}', false),
                  ],
                  size: 8,
                  color: PdfColors.grey800,
                ),
              ),
            ],
          ],
          // A report over Canadian trips says out loud when the boundary
          // readings are missing, rather than letting the range's first and
          // last readings stand in for them.
          if (coversCanada && missingReadings.isNotEmpty) ...[
            pw.SizedBox(height: 10),
            _edge(
              arabic,
              runs(
                [(f.t('periodReadingMissing'), false)],
                size: 9,
                color: PdfColors.grey700,
              ),
            ),
          ],
          pw.SizedBox(height: 18),
          pw.Text(f.t('rateBasis'), style: pw.TextStyle(font: boldFont, fontSize: 13)),
          pw.SizedBox(height: 6),
          for (final countryCode in _countriesIn(trips))
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 6),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    '${countryByCode(countryCode).authority} (${countryByCode(countryCode).code})',
                    style: pw.TextStyle(font: boldFont, fontSize: 10),
                  ),
                  for (final period in countryByCode(countryCode)
                      .periods
                      .where((p) => _periodUsed(trips, countryCode, p)))
                    // The dates and the source address go on their own lines:
                    // a row of runs cannot wrap, so a long address in the same
                    // row ran past the page margin and was cut off. The
                    // address is broken at a slash, with nothing added.
                    _edge(
                      arabic,
                      runs(
                        [
                          (_isoRange(period.from, period.to ?? period.from), true),
                        ],
                        size: 8,
                        color: PdfColors.grey700,
                      ),
                    ),
                    for (final piece
                        in _urlLines(countryByCode(countryCode).authorityUrl))
                      _edge(
                        arabic,
                        runs([(piece, true)], size: 8, color: PdfColors.grey700),
                      ),
                  // How long the record has to be kept, where the country
                  // publishes it. A log is evidence, and the period it must
                  // survive is part of the rule the app follows.
                  if (countryByCode(countryCode).retention != null)
                    _edge(
                      arabic,
                      runs(
                        [
                          (
                            f.t('retentionLine', {
                              'years':
                                  '${countryByCode(countryCode).retention!.years}',
                              'from': f.t(
                                countryByCode(countryCode).retention!.fromKey,
                              ),
                            }),
                            false,
                          ),
                        ],
                        size: 8,
                        color: PdfColors.grey700,
                      ),
                    ),
                ],
              ),
            ),
          pw.SizedBox(height: 10),
          pw.Text(
            f.t('reportNote'),
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
            textDirection: direction,
          ),
          pw.SizedBox(height: 3),
          _edge(
            arabic,
            runs(
              [
                (f.t('generatedOn'), false),
                (' ${_plain(DateTime.now(), 'yyyy-MM-dd')}', true),
              ],
              size: 8,
              color: PdfColors.grey700,
            ),
          ),
        ],
      ),
    );

    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory(p.join(dir.path, 'reports'));
    await folder.create(recursive: true);
    final name =
        'mileage_${_plain(from, 'yyyyMMdd')}_${_plain(to, 'yyyyMMdd')}.pdf';
    final file = File(p.join(folder.path, name));
    await file.writeAsBytes(await doc.save(), flush: true);
    return file;
  }

  /// A long source address, broken at a slash so it stays on the page. No
  /// character is added or removed: the pieces are the address itself.
  static List<String> _urlLines(String url, {int width = 96}) {
    if (url.length <= width) return [url];
    final out = <String>[];
    var rest = url;
    while (rest.length > width) {
      final cut = rest.lastIndexOf('/', width);
      final at = cut > width ~/ 2 ? cut + 1 : width;
      out.add(rest.substring(0, at));
      rest = rest.substring(at);
    }
    if (rest.isNotEmpty) out.add(rest);
    return out;
  }

  /// An amount for the page. The on-screen form carries left-to-right
  /// isolates so a phone's text engine keeps it together; a PDF lays out its
  /// own runs, and those marks would print as empty boxes there.
  static String _amount(double value, String currency, Strings s) =>
      Money.amount(value, currency, s.code)
          .replaceAll('\u2066', '')
          .replaceAll('\u2069', '');

  /// An Arabic page reads from the right, so its first column is the
  /// rightmost one. The pdf table lays its children out left to right
  /// whatever the page direction, so the order is set here.
  /// A date range as a document writes it: both dates year-month-day with a
  /// dash between them, so no joining word has to be translated and neither
  /// date can be reordered by the paragraph direction.
  static String _isoRange(DateTime from, DateTime to) =>
      '${_plain(from, 'yyyy-MM-dd')}  \u2013  '
      '${_plain(to, 'yyyy-MM-dd')}';

  /// A line of runs, hugging the edge the page reads from.
  /// The work-related distance and the business-use percentage for each
  /// period record, and, for Australia, the count of journeys the logbook
  /// still needs a detail for. The lines come back as pieces so the caller can
  /// draw them with the same run helper the rest of the page uses.
  List<(List<(String, bool)>, PdfColor)> _periodUseLines({
    required Strings f,
    required List<Trip> trips,
    required List<(String, PeriodReading)> readings,
  }) {
    final out = <(List<(String, bool)>, PdfColor)>[];
    for (final (name, r) in readings) {
      final country = controller.vehicles
              .where((v) => v.id == r.vehicleId)
              .map((v) => v.countryCode)
              .firstOrNull ??
          'CA';
      final use = periodUse(
        trips: trips.where((t) => t.vehicleId == r.vehicleId).toList(growable: false),
        countryCode: country,
        reading: r,
      );
      final label = readings.length > 1 && name.isNotEmpty ? '$name  ' : '';
      out.add((
        [
          ('${f.t('workDistance')} ', false),
          (label, false),
          ('${_reading(use.workKm)} ', true),
          (' ${_unitWord(country, f, use.workKm)}', false),
        ],
        PdfColors.grey800,
      ));
      // The percentage with its own denominator beside it: the work-related
      // distance and the period distance, in the same unit, so the two numbers
      // cannot be read against the wrong total.
      out.add((
        [
          ('${f.t('businessUsePeriod')} ', false),
          (label, false),
          (
            '${use.businessUsePct.toStringAsFixed(1)} %  '
            '(${_reading(use.workKm)} ${_unitWordFor(unitKm, f, use.workKm)} / '
            '${_reading(use.totalKm)} ${_unitWordFor(unitKm, f, use.totalKm)})',
            true
          ),
        ],
        PdfColors.grey800,
      ));
      if (use.outsidePeriodJourneys > 0) {
        out.add((
          [
            (
              f.t('journeysOutsidePeriod',
                  {'count': '${use.outsidePeriodJourneys}'}),
              false
            ),
          ],
          PdfColors.grey700,
        ));
      }
      // Canada sets the business use from a full year and allows a three-month
      // sample only against it, so the page says which of the two this period
      // is rather than leaving the reader to work it out from the dates.
      if (country == 'CA') {
        out.add((
          [
            (isBaseYearPeriod(r) ? f.t('baseYear') : f.t('samplePeriod'), false),
          ],
          PdfColors.grey700,
        ));
      }
      if (country == 'AU' && use.incompleteJourneys > 0) {
        out.add((
          [
            (
              f.t('logbookIncomplete',
                  {'count': '${use.incompleteJourneys}'}),
              false
            ),
          ],
          PdfColors.grey700,
        ));
      }
    }
    return out;
  }

  static pw.Widget _edge(bool arabic, List<pw.Widget> children) => pw.Align(
        alignment: arabic ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
        child: pw.Row(mainAxisSize: pw.MainAxisSize.min, children: children),
      );

  static List<pw.Widget> _order(bool arabic, List<pw.Widget> cells) =>
      arabic ? cells.reversed.toList() : cells;

  static pw.Widget _cell(
    String text,
    pw.Font font, {
    pw.Alignment? align,
  }) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 3),
        child: pw.Text(
          text,
          style: pw.TextStyle(font: font, fontSize: 9),
          textAlign: align == null
              ? pw.TextAlign.left
              : align == pw.Alignment.centerRight
                  ? pw.TextAlign.right
                  : pw.TextAlign.left,
        ),
      );

  static Set<String> _countriesIn(List<Trip> trips) =>
      trips.map((t) => t.countryCode).toSet();

  static bool _periodUsed(List<Trip> trips, String countryCode, RatePeriod period) =>
      trips.any((t) => t.countryCode == countryCode && period.covers(t.startAt));
}

/// The label a report screen and a file name both use.
String rangeLabel(DateTime from, DateTime to) =>
    '${_plain(from, 'yyyy-MM-dd')} - ${_plain(to, 'yyyy-MM-dd')}';

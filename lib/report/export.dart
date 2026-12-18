import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/models.dart';
import '../core/l10n/strings.dart';
import '../core/util/money.dart';
import '../data/providers.dart';
import '../rates/rate_data.dart';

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

  /// The unit a spreadsheet gets: Latin, so the column stays sortable and
  /// summable in any locale.
  String _unit(String countryCode) =>
      controller.showMiles(countryCode) ? 'mi' : 'km';

  /// The unit the page shows: the word the app's own screens use, which in
  /// Arabic is a word and not an abbreviation.

  String _reading(double? value) =>
      value == null ? '-' : Money.number(value, 'en');

  /// The first odometer reading logged inside the chosen range, and the trip
  /// it belongs to, so the page can say when it was taken.
  Trip? _firstReadingTrip(List<Trip> trips) {
    final ordered = [...trips]..sort((a, b) => a.startAt.compareTo(b.startAt));
    for (final t in ordered) {
      if (t.startOdometer != null) return t;
    }
    return null;
  }

  Trip? _lastReadingTrip(List<Trip> trips) {
    final ordered = [...trips]..sort((a, b) => a.startAt.compareTo(b.startAt));
    for (final t in ordered.reversed) {
      if (t.endOdometer != null) return t;
    }
    return null;
  }

  double? _firstReading(List<Trip> trips) => _firstReadingTrip(trips)?.startOdometer;

  double? _lastReading(List<Trip> trips) => _lastReadingTrip(trips)?.endOdometer;

  String _readingDate(List<Trip> trips, {required bool first}) {
    final t = first ? _firstReadingTrip(trips) : _lastReadingTrip(trips);
    return t == null ? '-' : DateFormat('yyyy-MM-dd').format(t.startAt);
  }

  /// The odometer at the period's two boundaries, per vehicle in the range,
  /// and the vehicles that have none recorded. The page and the drawn sheet
  /// both read from here, so they cannot disagree about what was recorded.
  ({List<(String, PeriodReading)> recorded, List<String> missing})
      boundaryReadings(List<Trip> trips, DateTime from, DateTime to) {
    final ids = <String>[];
    for (final t in trips) {
      if (!ids.contains(t.vehicleId)) ids.add(t.vehicleId);
    }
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

  String _distance(Trip t) => controller.distanceText(t.effectiveKm, t.countryCode);

  /// RFC 4180 quoting, so a client name with a comma does not shift a column.
  String _csvCell(String value) {
    if (value.contains(RegExp('[",\n\r]'))) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  Future<File> csv({
    required List<Trip> trips,
    required DateTime from,
    required DateTime to,
    String? client,
  }) async {
    final rows = <List<String>>[
      [
        'Date',
        'Start',
        'End',
        'Vehicle',
        'Country',
        'Purpose',
        'Category',
        'Client',
        'Distance',
        'Unit',
        'Distance (km)',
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
        DateFormat('yyyy-MM-dd').format(t.startAt),
        DateFormat('HH:mm').format(t.startAt),
        t.endAt == null ? '' : DateFormat('HH:mm').format(t.endAt!),
        vehicle ?? '',
        t.countryCode,
        t.purpose.name,
        t.categoryId,
        t.client,
        _distance(t),
        _unit(t.countryCode),
        t.effectiveKm.toStringAsFixed(1),
        q.period?.label ?? '',
        q.claimable ? q.amount.toStringAsFixed(2) : '',
        q.claimable ? q.currency : '',
        t.photoPath == null ? '' : 'yes',
        t.note,
      ]);
    }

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
        'mileage_${DateFormat('yyyyMMdd').format(from)}_${DateFormat('yyyyMMdd').format(to)}.csv';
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

    // The odometer at the fiscal period's own boundaries, when the person
    // recorded it. This is a different fact from the first and last reading
    // logged inside the range, and the page never substitutes one for the
    // other: Canada's tax office asks for the reading at the start and end of
    // the period, and no date filter can produce it.
    final boundary = boundaryReadings(trips, from, to);
    final recordedReadings = boundary.recorded;
    final missingReadings = boundary.missing;
    final coversCanada = _countriesIn(trips).contains('CA');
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
                    _cell(DateFormat('yyyy-MM-dd HH:mm').format(t.startAt), regular),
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
                      '${Money.number(controller.distanceIn(t.effectiveKm, t.countryCode), f.code)} \u00A0'
                      '${_unitWord(t.countryCode, f, controller.distanceIn(t.effectiveKm, t.countryCode))}',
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
          if (_firstReading(trips) != null || _lastReading(trips) != null) ...[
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
                      '(${DateFormat('yyyy-MM-dd').format(r.start)})', true),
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
                      '(${DateFormat('yyyy-MM-dd').format(r.end)})', true),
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
                  (
                    ' ${_unitWord(
                      controller.vehicles
                              .where((v) => v.id == r.vehicleId)
                              .map((v) => v.countryCode)
                              .firstOrNull ??
                          'CA',
                      f,
                      r.distance,
                    )}',
                    false
                  ),
                ],
                size: 9,
                color: PdfColors.grey800,
              ),
            ),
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
                (' ${DateFormat('yyyy-MM-dd').format(DateTime.now())}', true),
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
        'mileage_${DateFormat('yyyyMMdd').format(from)}_${DateFormat('yyyyMMdd').format(to)}.pdf';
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
      '${DateFormat('yyyy-MM-dd').format(from)}  \u2013  '
      '${DateFormat('yyyy-MM-dd').format(to)}';

  /// A line of runs, hugging the edge the page reads from.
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
    '${DateFormat('yyyy-MM-dd').format(from)} - ${DateFormat('yyyy-MM-dd').format(to)}';

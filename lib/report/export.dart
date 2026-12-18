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

  String _unit(String countryCode) =>
      controller.showMiles(countryCode) ? 'mi' : 'km';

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
    final bold = pw.Font.ttf(
      await rootBundle.load(
        arabic
            ? 'assets/fonts/almarai/Almarai-Bold.ttf'
            : 'assets/fonts/noto/NotoSans-Bold.ttf',
      ),
    );
    final direction = arabic ? pw.TextDirection.rtl : pw.TextDirection.ltr;

    final doc = pw.Document();
    final totals = controller.totalsByCurrency(trips);
    final km = controller.distanceKmOf(trips);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        textDirection: direction,
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        header: (context) => pw.Container(
          alignment: arabic ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
          margin: const pw.EdgeInsets.only(bottom: 12),
          child: pw.Text(
            '${f.t('mileageLog')}  ${f.range(from, to)}',
            style: pw.TextStyle(font: bold, fontSize: 11, color: PdfColors.grey700),
          ),
        ),
        build: (context) => [
          pw.Text(
            f.t('mileageReport'),
            style: pw.TextStyle(font: bold, fontSize: 22),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            '${f.trips(trips.length)}  ·  '
            '${Money.number(km, f.code)} ${f.t('km')}  ·  '
            '${totals.entries.map((e) => _amount(e.value, e.key, f)).join('  ')}',
            style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey800),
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
                  _cell(f.t('date'), bold),
                  _cell(f.t('vehicle'), bold),
                  _cell(f.t('purpose'), bold),
                  _cell(f.t('client'), bold),
                  _cell(f.t('distance'), bold, align: pw.Alignment.centerRight),
                  _cell(f.t('amount'), bold, align: pw.Alignment.centerRight),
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
                      '${Money.number(controller.distanceIn(t.effectiveKm, t.countryCode), f.code)} '
                      '${_unit(t.countryCode)}',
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
          pw.SizedBox(height: 18),
          pw.Text(f.t('rateBasis'), style: pw.TextStyle(font: bold, fontSize: 13)),
          pw.SizedBox(height: 6),
          for (final countryCode in _countriesIn(trips))
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 6),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    '${countryByCode(countryCode).authority} (${countryByCode(countryCode).code})',
                    style: pw.TextStyle(font: bold, fontSize: 10),
                  ),
                  for (final period in countryByCode(countryCode)
                      .periods
                      .where((p) => _periodUsed(trips, countryCode, p)))
                    pw.Text(
                      '${f.range(period.from, period.to)}  ·  '
                      '${countryByCode(countryCode).authorityUrl}',
                      style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
                    ),
                ],
              ),
            ),
          pw.SizedBox(height: 10),
          pw.Text(
            '${f.t('reportNote')} '
            '${f.t('generatedOn')} ${f.d(DateFormat('yyyy-MM-dd').format(DateTime.now()))}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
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

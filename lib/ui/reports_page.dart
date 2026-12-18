import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/ads/banner_ad_bar.dart';
import '../core/l10n/strings.dart';
import '../core/theme/app_theme.dart';
import '../data/providers.dart';
import '../report/export.dart';
import 'trips_page.dart';
import 'widgets.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  late DateTime _from = DateTime(DateTime.now().year, DateTime.now().month, 1);
  late DateTime _to = DateTime.now();
  String? _client;
  bool _busy = false;

  Future<void> _pickDate({required bool isFrom}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _from : _to,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 2, 12, 31),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _from = picked;
      } else {
        _to = picked;
      }
    });
  }

  Future<void> _export(AppController c, {required bool pdf}) async {
    final s = Strings.of(context);
    setState(() => _busy = true);
    try {
      final builder = ReportBuilder(c);
      final trips = builder.select(from: _from, to: _to, client: _client);
      final file = pdf
          ? await builder.pdf(
              trips: trips,
              from: _from,
              to: _to,
              client: _client,
              arabic: s.code == 'ar',
            )
          : await builder.csv(trips: trips, from: _from, to: _to, client: _client);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          subject: s.t('reportsTitle'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = Strings.of(context);
    final p = AppPalette.of(context);
    final builder = ReportBuilder(c);
    final trips = builder.select(from: _from, to: _to, client: _client);
    final totals = c.totalsByCurrency(trips);
    final clients = c.trips
        .map((t) => t.client.trim())
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: [
        PageHeader(kicker: s.t('reportsKicker'), title: s.t('reportsTitle')),
        const SizedBox(height: 8),
        Text(s.t('reportsIntro'), style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 16),
        SectionCard(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _pickDate(isFrom: true),
                      // A date button shrinks its label rather than pushing the
                      // row past the screen in a long language.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          '${s.t('fromDate')}  ${DateFormat('yyyy-MM-dd').format(_from)}',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _pickDate(isFrom: false),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          '${s.t('toDate')}  ${DateFormat('yyyy-MM-dd').format(_to)}',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: _client,
                isExpanded: true,
                decoration: InputDecoration(labelText: s.t('client')),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(s.t('allClients')),
                  ),
                  for (final client in clients)
                    DropdownMenuItem<String?>(
                      value: client,
                      child: Text(client),
                    ),
                ],
                onChanged: (v) => setState(() => _client = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          child: Row(
            children: [
              Expanded(
                child: Figure(
                  value: '${trips.length}',
                  label: s.t('tripsCount', {'n': '${trips.length}'}),
                ),
              ),
              Expanded(
                child: Figure(
                  value: c.distanceKmOf(trips).toStringAsFixed(1),
                  label: '${s.t('totalDistance')} (${s.t('km')})',
                ),
              ),
              Expanded(
                child: Figure(
                  value: totals.isEmpty
                      ? '-'
                      : totals.entries
                          .map((e) => e.value.toStringAsFixed(2))
                          .join(' + '),
                  label: totals.isEmpty
                      ? s.t('totalClaimable')
                      : '${s.t('totalClaimable')} (${totals.keys.join('/')})',
                  color: p.earned,
                  size: 22,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (trips.isEmpty)
          SectionCard(
            child: EmptyState(
              icon: Icons.table_chart_outlined,
              title: s.t('noTripsInRange'),
              body: s.t('reportsIntro'),
            ),
          )
        else
          SectionCard(
            title: s.t('tabTrips'),
            child: Column(
              children: [
                for (final t in trips) ...[
                  TripRow(trip: t, onTap: () => openTripEditor(context, t)),
                  if (t != trips.last) const Divider(height: 14),
                ],
              ],
            ),
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : () => _export(c, pdf: false),
                icon: const Icon(Icons.description_outlined),
                label: Text(s.t('exportCsv')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy ? null : () => _export(c, pdf: true),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: Text(s.t('exportPdf')),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          s.t('reportNote'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const BannerAdBar(),
      ],
    );
  }
}

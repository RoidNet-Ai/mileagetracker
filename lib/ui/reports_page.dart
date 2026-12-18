import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/ads/banner_ad_bar.dart';
import '../core/l10n/bidi.dart';
import '../core/l10n/strings.dart';
import '../core/theme/app_theme.dart';
import '../core/util/money.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../report/export.dart';
import 'motion.dart';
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
              s: s,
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
    final builder = ReportBuilder(c);
    final trips = builder.select(from: _from, to: _to, client: _client);
    final clients = c.trips
        .map((t) => t.client.trim())
        .where((name) => name.isNotEmpty)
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
                          '${s.t('fromDate')}  ${s.d(DateFormat('yyyy-MM-dd').format(_from))}',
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
                          '${s.t('toDate')}  ${s.d(DateFormat('yyyy-MM-dd').format(_to))}',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  s.t('client'),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: AppPalette.of(context).inkSoft,
                      ),
                ),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String?>(
                initialValue: _client,
                isExpanded: true,
                decoration: const InputDecoration(isDense: true),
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
        const SizedBox(height: 18),
        // The report itself, drawn, so the button is not a guess about what
        // comes out. It settles once when the range or the client changes.
        AnimatedSwitcher(
          duration: Motion.of(context, const Duration(milliseconds: 180)),
          child: trips.isEmpty
              ? SectionCard(
                  key: const ValueKey('empty'),
                  child: EmptyState(
                    icon: Icons.table_chart_outlined,
                    title: s.t('noTripsInRange'),
                    body: s.t('reportsIntro'),
                  ),
                )
              : _ReportSheet(
                  key: ValueKey(
                    '${_from.toIso8601String()}|${_to.toIso8601String()}|$_client',
                  ),
                  controller: c,
                  trips: trips,
                  from: _from,
                  to: _to,
                  client: _client,
                ),
        ),
        const SizedBox(height: 18),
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

/// The page the export will produce, drawn: the same columns, the first rows
/// of the range, and the total at the foot. It is code, not a picture of a
/// document, so it can never show rows that are not in the log.
class _ReportSheet extends StatelessWidget {
  const _ReportSheet({
    super.key,
    required this.controller,
    required this.trips,
    required this.from,
    required this.to,
    required this.client,
  });

  final AppController controller;
  final List<Trip> trips;
  final DateTime from;
  final DateTime to;
  final String? client;

  static const int _shown = 4;

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final p = AppPalette.of(context);
    final totals = controller.totalsByCurrency(trips);
    final km = controller.distanceKmOf(trips);
    final miles = controller.rangeUsesMiles(trips);
    final distance =
        trips.isEmpty ? 0.0 : controller.distanceIn(km, trips.first.countryCode);
    final shown = trips.take(_shown).toList();
    final rest = trips.length - shown.length;
    final summary = [
      s.trips(trips.length),
      '${Money.number(distance, s.code)} '
          '${s.unitFor(distance, miles: miles)}',
      if (totals.isNotEmpty)
        totals.entries
            .map((e) => Money.amount(e.value, e.key, s.code))
            .join('  ·  '),
    ].join('  ·  ');

    final cell = Theme.of(context).textTheme.bodySmall?.copyWith(
          fontSize: 8,
          color: p.ink,
          height: 1.25,
        );
    final head = cell?.copyWith(color: p.inkSoft, letterSpacing: 0.2);

    // A little air between the columns, so a word that exactly fills its
    // column does not run into the next one.
    Widget column(String text, int flex, {TextStyle? style, bool end = false}) =>
        Expanded(
          flex: flex,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: Text(
              text,
              style: style ?? cell,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: end ? TextAlign.end : TextAlign.start,
            ),
          ),
        );

    return Stack(
      children: [
        // A second page underneath, so it reads as a document rather than a
        // card that happens to have lines on it.
        Positioned(
          left: 10,
          right: 10,
          bottom: 0,
          height: 11,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: p.cardDeep,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(6)),
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: p.line),
            boxShadow: [
              BoxShadow(
                color: p.ink.withValues(alpha: 0.05),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${s.t('mileageLog')}  ${s.range(from, to)}',
                style: cell?.copyWith(fontSize: 8.5, color: p.inkSoft),
              ),
              const SizedBox(height: 7),
              Text(
                s.t('mileageReport'),
                // The theme's own heading style, so the family follows the
                // language and the other script stays as a fallback.
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontSize: 17,
                      color: p.ink,
                    ),
              ),
              const SizedBox(height: 2),
              Text(summary, style: cell?.copyWith(fontSize: 9, color: p.inkSoft)),
              if (client != null && client!.isNotEmpty)
                Text(
                  '${s.t('client')}: $client',
                  style: cell?.copyWith(fontSize: 9, color: p.inkSoft),
                ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                color: p.cardDeep,
                child: Row(
                  children: [
                    column(s.t('date'), 19, style: head),
                    column(s.t('vehicle'), 18, style: head),
                    column(s.t('purpose'), 17, style: head),
                    column(s.t('client'), 17, style: head),
                    column(s.t('distance'), 19, style: head, end: true),
                    column(s.t('amount'), 18, style: head, end: true),
                  ],
                ),
              ),
              for (final t in shown)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                  child: Row(
                    children: [
                      column(s.d(DateFormat('yyyy-MM-dd').format(t.startAt)), 19),
                      column(
                        controller.vehicles
                                .where((v) => v.id == t.vehicleId)
                                .map((v) => v.name)
                                .firstOrNull ??
                            '',
                        18,
                      ),
                      column(s.purposeLabel(t.purpose.name), 17),
                      column(t.client, 17),
                      column(
                        bidiIsolated(
                          '${Money.number(controller.distanceIn(t.effectiveKm, t.countryCode), s.code)} '
                          '${s.unitFor(
                            controller.distanceIn(t.effectiveKm, t.countryCode),
                            miles: controller.showMiles(t.countryCode),
                          )}',
                        ),
                        19,
                        end: true,
                      ),
                      column(
                        controller.quoteFor(t).claimable
                            ? Money.amount(
                                controller.quoteFor(t).amount,
                                controller.quoteFor(t).currency,
                                s.code,
                              )
                            : '—',
                        18,
                        end: true,
                      ),
                    ],
                  ),
                ),
              if (rest > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
                  child: Text(
                    s.moreTrips(rest),
                    style: cell?.copyWith(fontSize: 9, color: p.inkSoft),
                  ),
                ),
              const SizedBox(height: 8),
              Divider(height: 1, color: p.line),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.t('totalClaimable'),
                      style: cell?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: p.ink,
                      ),
                    ),
                  ),
                  Text(
                    totals.isEmpty
                        ? '—'
                        : totals.entries
                            .map((e) => Money.amount(e.value, e.key, s.code))
                            .join('  ·  '),
                    style: cell?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                      color: p.earned,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

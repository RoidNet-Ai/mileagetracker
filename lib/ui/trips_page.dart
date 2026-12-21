import 'package:material_ui/material_ui.dart';

import '../core/l10n/bidi.dart';
import '../core/l10n/digits.dart';
import '../core/l10n/strings.dart';
import '../core/theme/app_theme.dart';
import '../core/util/money.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../rates/rate_data.dart';
import '../report/logbook.dart';
import 'motion.dart';
import 'vehicle_dialog.dart';
import 'widgets.dart';

/// One line of the log: when, how far, for whom, and what it is worth.
class TripRow extends StatelessWidget {
  const TripRow({
    super.key,
    required this.trip,
    this.onTap,
    this.selected,
    this.onSelect,
  });

  final Trip trip;
  final VoidCallback? onTap;
  final bool? selected;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = Strings.of(context);
    final p = AppPalette.of(context);
    final quote = c.quoteFor(trip);
    final vehicle = c.vehicles.where((v) => v.id == trip.vehicleId).firstOrNull;
    final time =
        '${trip.startAt.hour.toString().padLeft(2, '0')}:${trip.startAt.minute.toString().padLeft(2, '0')}';

    return InkWell(
      onTap: onSelect ?? onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Row(
          children: [
            if (selected != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 10),
                child: Icon(
                  selected! ? Icons.check_circle : Icons.circle_outlined,
                  size: 20,
                  color: selected! ? p.route : p.inkSoft,
                ),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(s.d(time), style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Pill(
                          text: purposeLabel(s, trip.purpose.name),
                          tone: trip.purpose == Purpose.personal
                              ? PillTone.neutral
                              : PillTone.route,
                        ),
                      ),
                      if (trip.photoPath != null) ...[
                        const SizedBox(width: 6),
                        Icon(Icons.photo_camera_outlined, size: 15, color: p.inkSoft),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      bidiIsolated(
                        '${Money.number(trip.effectiveDistance, s.code)} '
                        '${s.unitFor(trip.effectiveDistance, miles: trip.unit == unitMiles)}',
                      ),
                      if (trip.autoRecorded) s.t('trackingRecorded'),
                      if (trip.rejectedFixCount > 0)
                        s.t('trackingRejectedFixes', {'n': '${trip.rejectedFixCount}'}),
                      if (trip.client.trim().isNotEmpty) trip.client,
                      if (vehicle != null) vehicle.name,
                    ].join('  ·  '),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              quote.claimable
                  ? Money.amount(quote.amount, quote.currency, s.code)
                  : s.t('notClaimable'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: quote.claimable ? p.earned : p.inkSoft,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

String _dayKey(DateTime d) => '${d.year}-${d.month}-${d.day}';

String _dayLabel(Strings s, DateTime d) {
  final now = DateTime.now();
  if (_dayKey(d) == _dayKey(now)) return s.t('today');
  if (_dayKey(d) == _dayKey(now.subtract(const Duration(days: 1)))) {
    return s.t('yesterday');
  }
  return s.d('${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
}

class TripsPage extends StatefulWidget {
  const TripsPage({super.key});

  @override
  State<TripsPage> createState() => _TripsPageState();
}

class _TripsPageState extends State<TripsPage> {
  bool _selecting = false;
  final _selected = <String>{};

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = Strings.of(context);
    final trips = c.trips.where((t) => !t.running).toList()
      ..sort((a, b) => b.startAt.compareTo(a.startAt));

    final byDay = <String, List<Trip>>{};
    for (final t in trips) {
      byDay.putIfAbsent(_dayKey(t.startAt), () => []).add(t);
    }
    // The longest day on the screen sets the scale for every day's glyph.
    final dayKm = {
      for (final entry in byDay.entries)
        entry.key: entry.value.fold<double>(0, (sum, t) => sum + t.effectiveKm),
    };

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: PageHeader(
            kicker: s.t('tabTrips'),
            title: s.t('tripsTitle'),
            trailing: trips.length < 2
                ? null
                : TextButton(
                    onPressed: () => setState(() {
                      _selecting = !_selecting;
                      _selected.clear();
                    }),
                    child: Text(_selecting ? s.t('cancel') : s.t('merge')),
                  ),
          ),
        ),
        if (_selecting)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: Text(s.t('mergeHint'),
                      style: Theme.of(context).textTheme.bodySmall),
                ),
                FilledButton(
                  onPressed: _selected.length < 2
                      ? null
                      : () async {
                          await c.mergeTrips(_selected.toList());
                          if (!context.mounted) return;
                          setState(() {
                            _selecting = false;
                            _selected.clear();
                          });
                        },
                  child: Text(s.t('mergeConfirm', {'n': '${_selected.length}'})),
                ),
              ],
            ),
          ),
        Expanded(
          child: trips.isEmpty
              ? EmptyState(
                  icon: Icons.route_outlined,
                  title: s.t('emptyTrips'),
                  body: s.t('emptyTripsBody'),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  children: [
                    for (final (dayIndex, entry) in byDay.entries.indexed) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 14, bottom: 6),
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                _dayLabel(s, entry.value.first.startAt),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium
                                    ?.copyWith(
                                      color: AppPalette.of(context).inkSoft,
                                      letterSpacing: 0.8,
                                    ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Spacer(),
                            // The day's own distance, in the same place on
                            // every header. The glyph that used to sit here
                            // read as a slider, which it never was.
                            Text(
                              '${Money.number(
                                entry.value.first.unit == unitMiles
                                    ? (dayKm[entry.key] ?? 0) / kmPerMile
                                    : (dayKm[entry.key] ?? 0),
                                s.code,
                              )} ${entry.value.first.unit == unitMiles ? s.t('mi') : s.t('km')}',
                              maxLines: 1,
                              softWrap: false,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(
                                    color: AppPalette.of(context).inkSoft,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      EnterOnce(
                        delay: Duration(milliseconds: 45 * dayIndex),
                        child: SectionCard(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        child: Column(
                          children: [
                            for (final t in entry.value) ...[
                              TripRow(
                                trip: t,
                                selected: _selecting ? _selected.contains(t.id) : null,
                                onSelect: _selecting
                                    ? () => setState(() {
                                          if (!_selected.add(t.id)) {
                                            _selected.remove(t.id);
                                          }
                                        })
                                    : null,
                                onTap: () => openTripEditor(context, t),
                              ),
                              if (t != entry.value.last) const Divider(height: 12),
                            ],
                          ],
                        ),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

/// Edit one trip, including its purpose, its distance and its photo, or delete
/// it. Everything the report later reads is editable here.
Future<void> openTripEditor(BuildContext context, Trip trip) async {
  final c = AppScope.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => TripEditorSheet(trip: trip, controller: c),
  );
}

class TripEditorSheet extends StatefulWidget {
  const TripEditorSheet({super.key, required this.trip, required this.controller});
  final Trip trip;
  final AppController controller;

  @override
  State<TripEditorSheet> createState() => _TripEditorSheetState();
}

class _TripEditorSheetState extends State<TripEditorSheet> {
  late final TextEditingController _km =
      TextEditingController(text: widget.trip.effectiveDistance.toStringAsFixed(1));
  late final TextEditingController _client =
      TextEditingController(text: widget.trip.client);
  late final TextEditingController _note = TextEditingController(text: widget.trip.note);
  late final TextEditingController _destination =
      TextEditingController(text: widget.trip.toAddress);
  late final TextEditingController _odoStart =
      TextEditingController(text: _odoText(widget.trip.startOdometer));
  late final TextEditingController _odoEnd =
      TextEditingController(text: _odoText(widget.trip.endOdometer));
  late Purpose _purpose = widget.trip.purpose;
  late String _category = widget.trip.categoryId;
  String? _error;

  /// A whole reading stays whole; a decimal is kept as the person typed it.
  static String _odoText(double? v) =>
      v == null ? '' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v');

  static double? _odoValue(String text) => parseDecimal(text);

  /// The line that tells the person the distance is coming from the readings
  /// they entered, when the number in the distance field disagrees with the
  /// pair. The pair wins: it is the evidence.
  String? _odometerNote(Strings s) {
    final start = _odoValue(_odoStart.text);
    final end = _odoValue(_odoEnd.text);
    if (start == null || end == null || end <= start) return null;
    final typed = parseDecimal(_km.text);
    if (typed == null || (typed - (end - start)).abs() <= 0.05) return null;
    return s.t('distanceFromOdometer', {
      'value': (end - start).toStringAsFixed(1),
      'unit': widget.trip.unit == unitMiles ? s.t('mi') : s.t('km'),
    });
  }

  @override
  void dispose() {
    _km.dispose();
    _client.dispose();
    _note.dispose();
    _destination.dispose();
    _odoStart.dispose();
    _odoEnd.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final p = AppPalette.of(context);
    final quote = widget.controller.quoteFor(widget.trip);
    final country = countryByCode(widget.trip.countryCode);

    return Container(
      decoration: BoxDecoration(
        color: p.paper,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.t('edit'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              '${s.t(country.nameKey)} · ${s.d(_dayLabel(s, widget.trip.startAt))}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _km,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: s.t('distance'),
                suffixText: widget.trip.unit == unitMiles ? s.t('mi') : s.t('km'),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            // The ATO logbook asks for the odometer at the start and at the
            // end of every work journey, so the pair is editable here and is
            // never thrown away by a correction to another field.
            TextField(
              controller: _odoStart,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: s.t('odometerStart'),
                suffixText: widget.trip.unit == unitMiles ? s.t('mi') : s.t('km'),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _odoEnd,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: s.t('odometerEnd'),
                suffixText: widget.trip.unit == unitMiles ? s.t('mi') : s.t('km'),
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (_odometerNote(s) != null) ...[
              const SizedBox(height: 6),
              Text(
                _odometerNote(s)!,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: p.inkSoft),
              ),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<Purpose>(
              initialValue: _purpose,
              isExpanded: true,
              decoration: InputDecoration(labelText: s.t('purpose')),
              items: [
                for (final purpose in Purpose.values)
                  DropdownMenuItem(
                    value: purpose,
                    child: Text(purposeLabel(s, purpose.name)),
                  ),
              ],
              onChanged: (v) => setState(() {
                _purpose = v ?? _purpose;
                _error = null;
              }),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _category,
              isExpanded: true,
              decoration: InputDecoration(labelText: s.t('category')),
              items: [
                for (final cat in widget.controller.categories)
                  DropdownMenuItem(
                    value: cat.id,
                    child: Text(s.t(cat.nameKey ?? 'catOtherBusiness')),
                  ),
              ],
              onChanged: (v) => setState(() => _category = v ?? _category),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _destination,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: s.t('destination'),
                hintText: s.t('destinationHint'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _client,
              decoration: InputDecoration(labelText: s.t('client')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: s.t('reason'),
                hintText: s.t('reasonHint'),
              ),
            ),
            const SizedBox(height: 14),
            SectionCard(
              color: p.cardDeep,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FactRow(
                    label: s.t('claimable'),
                    value: quote.claimable
                        ? Money.amount(quote.amount, quote.currency, s.code)
                        : s.t(quote.reasonKey ?? 'notClaimable'),
                  ),
                  if (quote.period != null)
                    FactRow(
                      label: s.t('inForce'),
                      value: s.range(quote.period!.from, quote.period!.to),
                    ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: p.inkSoft,
                    ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await widget.controller.deleteTrip(widget.trip.id);
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.delete_outline),
                    label: Text(s.t('delete')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () async {
                      final typed = parseDecimal(_km.text) ??
                          widget.trip.effectiveDistance;
                      final destination = _destination.text.trim();
                      final reason = _note.text.trim();
                      // The ATO logbook is the reason these two are asked
                      // for, so a work journey in Australia cannot be saved
                      // without them: a log with a hole in it is not a
                      // logbook the tax office accepts.
                      if (widget.trip.countryCode == 'AU' &&
                          AtoLogbook.isWorkJourney(_purpose)) {
                        if (destination.isEmpty) {
                          setState(() => _error = s.t('destinationRequired'));
                          return;
                        }
                        if (reason.isEmpty) {
                          setState(() => _error = s.t('reasonRequired'));
                          return;
                        }
                      }
                      final startOdo = _odoValue(_odoStart.text);
                      final endOdo = _odoValue(_odoEnd.text);
                      await widget.controller.updateTrip(widget.trip.copyWith(
                        distance: typed,
                        startOdometer: startOdo,
                        endOdometer: endOdo,
                        clearOdometers: true,
                        purpose: _purpose,
                        categoryId: _category,
                        client: _client.text.trim(),
                        toAddress: destination,
                        note: reason,
                      ));
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    child: Text(s.t('save')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Pick the vehicle a new trip starts on.
Future<void> openVehiclePicker(BuildContext context) async {
  final c = AppScope.of(context);
  final s = Strings.of(context);
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final p = AppPalette.of(sheetContext);
      // A Material, not a decorated box: a ListTile paints its ink on the
      // nearest Material, and a coloured box above it hides every splash.
      // Scrollable too, so a driver with several vehicles can always reach
      // the last row and the button under it instead of finding them below
      // the bottom of the screen.
      return Material(
        color: p.paper,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.t('vehicle'), style: Theme.of(sheetContext).textTheme.titleLarge),
              const SizedBox(height: 10),
              for (final v in c.vehicles)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.directions_car_outlined),
                  title: Text(v.name),
                  subtitle: Text(s.t(countryByCode(v.countryCode).nameKey)),
                  trailing: c.currentVehicle?.id == v.id
                      ? Icon(Icons.check, color: p.route)
                      : null,
                  onTap: () async {
                    await c.saveSettings(c.settings.copyWith(defaultVehicleId: v.id));
                    if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                  },
                ),
              // The picker could switch between vehicles but never add one, so
              // the only way to a second vehicle was Settings, and that button
              // answered with a sheet that could not sell anything. Adding
              // belongs here, beside the list it adds to.
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    showAddVehicleDialog(context, c, s);
                  },
                  icon: const Icon(Icons.add),
                  label: Text(s.t('newVehicle')),
                ),
              ),
          ],
          ),
        ),
      );
    },
  );
}

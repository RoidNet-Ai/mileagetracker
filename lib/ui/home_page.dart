import 'dart:async';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/ads/fullscreen_ads.dart';
import '../core/l10n/digits.dart';
import '../core/l10n/strings.dart';
import '../core/theme/app_theme.dart';
import '../core/util/money.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../rates/rate_data.dart';
import '../rates/rate_engine.dart';
import '../report/logbook.dart';
import 'artwork.dart';
import 'motion.dart';
import 'trips_page.dart';
import 'vehicle_dialog.dart';
import 'widgets.dart';
import 'wide.dart';

/// The one screen that has to be fast: the year's figure at the top, one
/// button to start, one to stop, and the odometer either time.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _odometer = TextEditingController();
  final _running = ValueNotifier<bool>(false);
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // The clock only repaints while a trip is running, so an idle screen is
    // completely still: no wake-ups, no frames, nothing draining the battery.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      // The flag is set in build, so the timer never touches the widget tree
      // from outside a frame.
      if (_running.value) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _running.dispose();
    _odometer.dispose();
    super.dispose();
  }

  Future<void> _start(AppController c) async {
    final odo = parseDecimal(_odometer.text);
    final v = c.currentVehicle;
    // The reading is stored as typed, with the unit the field was labelled
    // with, so a mile is never silently recorded as a kilometre.
    await c.startTrip(
      odometer: odo,
      unit: v == null
          ? unitKm
          : (c.showMiles(v.countryCode) ? unitMiles : unitKm),
    );
    _odometer.clear();
    if (mounted) setState(() {});
  }

  Future<void> _stop(AppController c, Trip trip) async {
    final saved = await showAppSheet<Trip>(
      context,
      isScrollControlled: true,
      builder: (_) => SaveTripSheet(trip: trip),
    );
    if (saved != null && mounted) {
      setState(() {});
      // Natural break: the trip is saved and the sheet is closed.
      FullscreenAds.maybeShowInterstitial();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = Strings.of(context);
    final p = AppPalette.of(context);
    final running = c.runningTrip;
    _running.value = running != null;
    final vehicle = c.currentVehicle;

    if (vehicle == null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [
          PageHeader(kicker: s.t('tabDrive'), title: s.t('tripsTitle')),
          const SizedBox(height: 18),
          SectionCard(
            child: EmptyState(
              icon: Icons.directions_car_outlined,
              title: s.t('newVehicle'),
              body: s.t('noVehicleBody'),
              action: FilledButton.icon(
                onPressed: () => showAddVehicleDialog(context, c, s),
                icon: const Icon(Icons.add),
                label: Text(s.t('newVehicle')),
              ),
            ),
          ),
        ],
      );
    }

    final country = countryByCode(vehicle.countryCode);
    final yearStart = country.taxYearStart(DateTime.now());
    final yearTrips =
        c.trips.where((t) => !t.running && !t.startAt.isBefore(yearStart));
    final yearTotals = c.totalsByCurrency(yearTrips);
    final yearKm = c.distanceKmOf(yearTrips);
    final unit = c.showMiles(vehicle.countryCode) ? s.t('mi') : s.t('km');
    final yearDistance =
        Money.number(c.distanceIn(yearKm, vehicle.countryCode), s.code);
    // With nothing claimed yet the big number is the distance, not a dash: on a
    // first run the dash was the largest thing on the screen and said nothing.
    final headline = yearTotals.isEmpty
        ? '$yearDistance $unit'
        : yearTotals.entries
            .map((e) => Money.amount(e.value, e.key, s.code))
            .join('  ');
    final heroCaption = yearTotals.isEmpty
        ? s.t('yearToDate')
        : '${s.t('yearToDate')}  ·  $yearDistance $unit';

    final today = DateTime.now();
    final todayTrips = c.trips.where((t) =>
        !t.running &&
        t.startAt.year == today.year &&
        t.startAt.month == today.month &&
        t.startAt.day == today.day);
    final todayKm = c.distanceKmOf(todayTrips);
    // The day's distance in the unit this vehicle uses, and the unit word that
    // agrees with that number in the current language.
    final todayDistance =
        c.showMiles(vehicle.countryCode) ? todayKm / kmPerMile : todayKm;
    final todayTotals = c.totalsByCurrency(todayTrips);

    // A tablet has room for both halves at once: the year and the button on
    // one side, today and the log on the other. A phone keeps the column.
    final hero = 
        // The year's figure is the screen, not a card on it: one tinted plate
        // from the top edge down, the vehicle and its country inside it, and
        // the road closing it at the bottom. Everything below sits on paper.
        Container(
          decoration: BoxDecoration(
            color: p.routeSoft,
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(30),
            ),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 10, 0),
                child: Row(
                  children: [
                    Flexible(
                      child: Pill(
                        text: vehicle.name,
                        tone: PillTone.plate,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Pill(
                        text: s.t(country.nameKey),
                        tone: PillTone.plateQuiet,
                      ),
                    ),
                    const SizedBox(width: 2),
                    IconButton(
                      tooltip: s.t('vehicle'),
                      onPressed: () => openVehiclePicker(context),
                      icon: Icon(Icons.swap_horiz, color: p.route),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: RouteHero(
                headline: headline,
                caption: heroCaption,
                progress: _yearProgress(yearKm, vehicle.countryCode),
                running: running != null,
                plate: true,
                settle: '$headline|$yearDistance|${vehicle.id}',
              ),
              ),
            ],
          ),
        );

    final controls = 
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
        const SizedBox(height: 4),
        AnimatedSwitcher(
          duration: Motion.of(context, Motion.quick),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.04),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: running != null
              ? _runningCard(context, c, s, running)
              : _startButton(context, c, s, vehicle),
        ),
        const SizedBox(height: 20),
        // Today is a band on the paper, not another card: one hairline above
        // it, a label, two figures, the week. The screen then has two levels
        // instead of a stack of identical boxes.
        Container(
          padding: const EdgeInsets.only(top: 14),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: p.line)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.t('todayTotal'),
                style: Theme.of(context)
                    .textTheme
                    .labelMedium
                    ?.copyWith(color: p.inkSoft, letterSpacing: 0.6),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: EarnedSettle(
                      trigger: todayTrips.length,
                      child: AnimatedFigure(
                        value: todayDistance,
                        format: (v) => Money.number(v, s.code),
                        // "Distance (mi)" read like a form field label. The
                        // figure carries the unit itself, in the smaller size,
                        // and the caption is just the word.
                        label: s.t('distance'),
                        unit: s.unitFor(
                          todayDistance,
                          miles: c.showMiles(vehicle.countryCode),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: todayTotals.length == 1
                        ? AnimatedFigure(
                            value: todayTotals.values.first,
                            format: (v) => Money.amount(
                              v,
                              todayTotals.keys.first,
                              s.code,
                            ),
                            label: s.t('claimable'),
                            color: p.earned,
                            size: 22,
                          )
                        : Figure(
                            value: todayTotals.isEmpty
                                ? '-'
                                : todayTotals.entries
                                    .map((e) => Money.amount(e.value, e.key, s.code))
                                    .join('  '),
                            label: s.t('claimable'),
                            color: p.earned,
                            size: 22,
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              WeekBars(values: _lastSevenDays(c), today: today.weekday - 1),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _recent(context, c, s),
        const SizedBox(height: 24),
            ],
          ),
        );

    if (Wide.of(context)) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [hero, const SizedBox(height: 24)],
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            flex: 5,
            child: ListView(
              padding: const EdgeInsets.only(top: 16, bottom: 24),
              children: [controls],
            ),
          ),
        ],
      );
    }
    return ListView(
      padding: EdgeInsets.zero,
      children: [hero, controls],
    );
  }

  /// How far through the tax year the log has come. Where the country caps the
  /// distance (Australia's 5,000 km), the bar follows that cap instead.
  double _yearProgress(double km, String countryCode) {
    final country = countryByCode(countryCode);
    final cap = country.periodFor(DateTime.now())?.annualCap;
    if (cap != null) {
      final used = RateEngine.toUnit(km, country.unit);
      return cap == 0 ? 0 : (used / cap).clamp(0.0, 1.0);
    }
    final start = country.taxYearStart(DateTime.now());
    final end = country.taxYearEnd(DateTime.now());
    final total = end.difference(start).inDays;
    final gone = DateTime.now().difference(start).inDays;
    return total == 0 ? 0 : (gone / total).clamp(0.0, 1.0);
  }

  List<double> _lastSevenDays(AppController c) {
    final now = DateTime.now();
    return [
      for (var i = 6; i >= 0; i--)
        c.distanceKmOf(c.trips.where((t) {
          final d = now.subtract(Duration(days: i));
          return !t.running &&
              t.startAt.year == d.year &&
              t.startAt.month == d.month &&
              t.startAt.day == d.day;
        })),
    ];
  }

  Widget _startButton(BuildContext context, AppController c, Strings s, Vehicle v) {
    final p = AppPalette.of(context);
    return Column(
      children: [
        Pressable(
          child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
          onPressed: () => _start(c),
          icon: const Icon(Icons.play_arrow_rounded, size: 28),
          label: Text(s.t('startTrip')),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 74),
            backgroundColor: p.route,
            textStyle: TextStyle(
              fontFamily: AppType.bodyFamily(s.code == 'ar'),
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          s.t('tapToStart'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _odometer,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            isDense: true,
            labelText: s.t('odometerStart'),
            suffixText: c.showMiles(v.countryCode) ? s.t('mi') : s.t('km'),
          ),
        ),
      ],
    );
  }

  Widget _runningCard(BuildContext context, AppController c, Strings s, Trip trip) {
    final p = AppPalette.of(context);
    return SectionCard(
      color: p.amberSoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Pill(text: s.t('runningNow'), tone: PillTone.amber),
              const SizedBox(width: 10),
              BreathingDot(color: p.amber, active: true),
            ],
          ),
          const SizedBox(height: 12),
          RunningClock(
            start: trip.startAt,
            format: (elapsed) {
              final hh = elapsed.inHours.toString().padLeft(2, '0');
              final mm = (elapsed.inMinutes % 60).toString().padLeft(2, '0');
              final ss = (elapsed.inSeconds % 60).toString().padLeft(2, '0');
              return s.d('$hh:$mm:$ss');
            },
            style: TextStyle(
              fontFamily: AppType.displayFamily(s.code == 'ar'),
              fontSize: 46,
              fontWeight: AppType.displayWeight(s.code == 'ar'),
              color: p.ink,
              height: 1.05,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${s.t('odometerStart')}: ${trip.startOdometer?.toStringAsFixed(0) ?? '-'}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          Pressable(
            child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
            onPressed: () => _stop(c, trip),
            icon: const Icon(Icons.stop_rounded),
            label: Text(s.t('stopTrip')),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 64),
              backgroundColor: p.ink,
              textStyle: TextStyle(
                fontFamily: AppType.bodyFamily(s.code == 'ar'),
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ),
          ),
        ],
      ),
    );
  }

  Widget _recent(BuildContext context, AppController c, Strings s) {
    final recent = c.trips.where((t) => !t.running).toList()
      ..sort((a, b) => b.startAt.compareTo(a.startAt));
    if (recent.isEmpty) {
      return SectionCard(
        child: EmptyState(
          icon: Icons.route_outlined,
          title: s.t('emptyTrips'),
          body: s.t('emptyTripsBody'),
        ),
      );
    }
    final shown = recent.take(4).toList();
    return SectionCard(
      title: s.t('tripsTitle'),
      child: Column(
        children: [
          for (final (i, t) in shown.indexed) ...[
            EnterOnce(
              delay: Duration(milliseconds: 40 * i),
              child: TripRow(trip: t, onTap: () => openTripEditor(context, t)),
            ),
            if (t != shown.last) const Divider(height: 18),
          ],
        ],
      ),
    );
  }
}

/// The sheet that finishes a trip. Two fields are always visible, because a
/// record needs them: the end odometer (or the distance) and the destination,
/// which is what the ATO asks for beside the reason. Everything else is one tap
/// away, so stopping a trip is still two taps and a number.
class SaveTripSheet extends StatefulWidget {
  const SaveTripSheet({super.key, required this.trip});
  final Trip trip;

  @override
  State<SaveTripSheet> createState() => _SaveTripSheetState();
}

class _SaveTripSheetState extends State<SaveTripSheet> {
  final _odometer = TextEditingController();
  final _distance = TextEditingController();
  final _destination = TextEditingController();
  final _reason = TextEditingController();
  final _client = TextEditingController();
  Purpose _purpose = Purpose.business;
  String _category = 'otherbusiness';
  String? _photoPath;
  bool _busy = false;
  bool _details = false;
  String? _error;

  @override
  void dispose() {
    _odometer.dispose();
    _distance.dispose();
    _destination.dispose();
    _reason.dispose();
    _client.dispose();
    super.dispose();
  }

  Future<void> _photo() async {
    final picker = ImagePicker();
    final shot = await picker.pickImage(source: ImageSource.camera, imageQuality: 80);
    if (shot == null) return;
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory(p.join(dir.path, 'odometer'));
    await folder.create(recursive: true);
    final target = p.join(folder.path, '${widget.trip.id}.jpg');
    await File(shot.path).copy(target);
    setState(() => _photoPath = target);
  }

  Future<void> _save(AppController c) async {
    final s = Strings.of(context);
    // The ATO logbook needs the destination and the reason for every work
    // journey, so a work journey in Australia is not saved without them.
    if (widget.trip.countryCode == 'AU' &&
        AtoLogbook.isWorkJourney(_purpose)) {
      if (_destination.text.trim().isEmpty) {
        setState(() => _error = s.t('destinationRequired'));
        return;
      }
      if (_reason.text.trim().isEmpty) {
        setState(() => _error = s.t('reasonRequired'));
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final endOdo = parseDecimal(_odometer.text);
    final typed = parseDecimal(_distance.text);
    final trip = widget.trip.copyWith(
      endAt: DateTime.now(),
      endOdometer: endOdo,
      // Exactly what was typed, in the unit the field showed.
      distance: typed,
      purpose: _purpose,
      categoryId: _category,
      client: _client.text.trim(),
      toAddress: _destination.text.trim(),
      note: _reason.text.trim(),
      photoPath: _photoPath,
      running: false,
    );
    await c.updateTrip(trip);
    if (mounted) Navigator.of(context).pop(trip);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final s = Strings.of(context);
    final p = AppPalette.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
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
              Text(s.t('stopTrip'), style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _odometer,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: s.t('odometerEnd'),
                        // The unit the trip was opened in, which is the unit
                        // this reading will be stored in.
                        suffixText: widget.trip.unit == unitMiles
                            ? s.t('mi')
                            : s.t('km'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _distance,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: s.t('distance'),
                        suffixText: widget.trip.unit == unitMiles
                            ? s.t('mi')
                            : s.t('km'),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _destination,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: s.t('destination'),
                  hintText: s.t('destinationHint'),
                ),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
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
                onChanged: (v) => setState(() => _purpose = v ?? Purpose.business),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => setState(() => _details = !_details),
                  icon: Icon(
                    _details ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                  ),
                  label: Text(_details ? s.t('hideDetails') : s.t('addDetails')),
                ),
              ),
              // The reason is a detail everywhere except Australia, where the
              // logbook needs it on every work journey, so there it is asked
              // for without opening anything.
              if (_details || widget.trip.countryCode == 'AU') ...[
                TextField(
                  controller: _reason,
                  decoration: InputDecoration(
                    labelText: s.t('reason'),
                    hintText: s.t('reasonHint'),
                  ),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                ),
                const SizedBox(height: 12),
              ],
              if (_details) ...[
                DropdownButtonFormField<String>(
                  initialValue: _category,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: s.t('category')),
                  items: [
                    for (final cat in c.categories)
                      DropdownMenuItem(
                        value: cat.id,
                        child: Text(s.t(cat.nameKey ?? 'catOtherBusiness')),
                      ),
                  ],
                  onChanged: (v) =>
                      setState(() => _category = v ?? 'otherbusiness'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _client,
                  decoration: InputDecoration(
                    labelText: s.t('client'),
                    hintText: s.t('clientHint'),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _photo,
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: Text(
                        _photoPath == null ? s.t('takePhoto') : s.t('photoSaved'),
                      ),
                    ),
                    const Spacer(),
                    if (_photoPath != null)
                      Icon(Icons.check_circle, color: p.earned, size: 20),
                  ],
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: p.inkSoft),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _busy ? null : () => _save(c),
                  child: Text(s.t('save')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

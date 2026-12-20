import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../rates/rate_data.dart';
import '../rates/rate_engine.dart';
import 'models.dart';
import 'store.dart';

/// One place that owns the log. Screens read from it and call it; nothing else
/// touches the file.
class AppController extends ChangeNotifier {
  AppController(this.store);

  final AppStore store;
  static const engine = RateEngine();

  AppData get data => store.data;
  List<Trip> get trips => store.data.trips;
  List<Vehicle> get vehicles => store.data.vehicles;
  List<Category> get categories => store.data.categories;
  List<PeriodReading> get periodReadings => store.data.periodReadings;
  AppSettings get settings => store.data.settings;

  static Future<AppController> load() async {
    final dir = await getApplicationDocumentsDirectory();
    final store = await AppStore.open(Directory('${dir.path}/log'));
    return AppController(store);
  }

  /// The vehicle a new trip starts on: the chosen one, else the first.
  Vehicle? get currentVehicle {
    if (vehicles.isEmpty) return null;
    final id = settings.defaultVehicleId;
    if (id != null) {
      for (final v in vehicles) {
        if (v.id == id) return v;
      }
    }
    return vehicles.first;
  }

  Trip? get runningTrip {
    for (final t in trips) {
      if (t.running) return t;
    }
    return null;
  }

  String _newId() => '${DateTime.now().microsecondsSinceEpoch}';

  Future<void> addVehicle(Vehicle v) async {
    await store.replace(AppData(
      trips: trips,
      vehicles: [...vehicles, v],
      categories: categories,
      periodReadings: data.periodReadings,
      // A vehicle that was just added is the one the next trip starts on:
      // adding it and then logging into the old one is the same silence as a
      // button that does nothing.
      settings: settings.copyWith(defaultVehicleId: v.id),
    ));
    notifyListeners();
  }

  Future<void> saveSettings(AppSettings s) async {
    // Repaint first, write behind it. A language or unit change is a repaint,
    // not a disk operation: waiting for the save made the screen sit in the
    // old language until the whole log had been written.
    store.data = AppData(
      trips: trips,
      vehicles: vehicles,
      categories: categories,
      periodReadings: data.periodReadings,
      settings: s,
    );
    notifyListeners();
    await store.save();
  }

  Future<Trip> startTrip({double? odometer, String? client, String unit = unitKm}) async {
    final v = currentVehicle;
    if (v == null) throw StateError('no vehicle');
    final trip = Trip(
      id: _newId(),
      vehicleId: v.id,
      purpose: Purpose.business,
      categoryId: 'otherbusiness',
      countryCode: v.countryCode,
      startAt: DateTime.now(),
      startOdometer: odometer,
      unit: unit,
      client: client ?? '',
      running: true,
    );
    await store.replace(AppData(
      trips: [...trips, trip],
      vehicles: vehicles,
      categories: categories,
      periodReadings: data.periodReadings,
      settings: settings,
    ));
    notifyListeners();
    return trip;
  }

  /// A trip the app recorded by itself, from a drive it detected. It lands in
  /// the same log as a tapped one, on the vehicle that is current, and the
  /// screen marks it so its purpose gets a second look before it is claimed.
  Future<void> addRecordedTrip(Trip trip) async {
    await store.replace(AppData(
      trips: [...trips, trip],
      vehicles: vehicles,
      categories: categories,
      periodReadings: data.periodReadings,
      settings: settings,
    ));
    notifyListeners();
  }

  /// Replaces the whole log, which is what a restore does. The store writes it
  /// the same way it writes any other change: a new file beside the old one,
  /// renamed over it, with the previous version kept.
  Future<void> restoreLog(AppData next) async {
    await store.replace(next);
    notifyListeners();
  }

  Future<void> updateTrip(Trip trip) async {
    final next = trips.map((t) => t.id == trip.id ? trip : t).toList();
    await store.replace(AppData(
      trips: next,
      vehicles: vehicles,
      categories: categories,
      periodReadings: data.periodReadings,
      settings: settings,
    ));
    notifyListeners();
  }

  Future<void> deleteTrip(String id) async {
    await store.replace(AppData(
      trips: trips.where((t) => t.id != id).toList(),
      vehicles: vehicles,
      categories: categories,
      periodReadings: data.periodReadings,
      settings: settings,
    ));
    notifyListeners();
  }

  /// Saves the odometer at the two boundaries of a fiscal period. A later
  /// entry for the same vehicle and the same period replaces the earlier one,
  /// so a correction does not leave two readings claiming the same period.
  Future<void> savePeriodReading(PeriodReading reading) async {
    final next = [
      for (final r in periodReadings)
        if (!(r.vehicleId == reading.vehicleId &&
            r.start.year == reading.start.year))
          r,
      reading,
    ];
    await store.replace(AppData(
      trips: trips,
      vehicles: vehicles,
      categories: categories,
      periodReadings: next,
      settings: settings,
    ));
    notifyListeners();
  }

  /// The boundary reading that covers a range, or null when none was recorded.
  PeriodReading? periodReadingFor(
    String vehicleId,
    DateTime from,
    DateTime to,
  ) {
    final covering = periodReadings
        .where((r) => r.vehicleId == vehicleId)
        .where((r) => !r.start.isAfter(to) && !r.end.isBefore(from))
        .toList()
      ..sort((a, b) => b.start.compareTo(a.start));
    return covering.isEmpty ? null : covering.first;
  }

  /// Merges [ids] into the earliest of them: the distance and the times are
  /// combined, the purpose, category, client and photo of the first are kept.
  /// A merged trip keeps its own id, so a link to it still resolves.
  Future<Trip?> mergeTrips(List<String> ids) async {
    final picked = trips.where((t) => ids.contains(t.id)).toList()
      ..sort((a, b) => a.startAt.compareTo(b.startAt));
    if (picked.length < 2) return null;
    final first = picked.first;
    var km = 0.0;
    DateTime? end;
    for (final t in picked) {
      km += t.effectiveKm;
      final e = t.endAt;
      if (e != null && (end == null || e.isAfter(end))) end = e;
    }
    final mergedDistance =
        first.unit == unitMiles ? km / kmPerMile : km;
    final merged = Trip(
      id: first.id,
      vehicleId: first.vehicleId,
      purpose: first.purpose,
      categoryId: first.categoryId,
      countryCode: first.countryCode,
      startAt: first.startAt,
      endAt: end,
      startOdometer: first.startOdometer,
      endOdometer: null,
      distance: mergedDistance,
      unit: first.unit,
      client: first.client,
      note: first.note,
      photoPath: first.photoPath,
    );
    final next = <Trip>[
      for (final t in trips)
        if (t.id == first.id)
          merged
        else if (!ids.contains(t.id))
          t,
    ];
    await store.replace(AppData(
      trips: next,
      vehicles: vehicles,
      categories: categories,
      periodReadings: data.periodReadings,
      settings: settings,
    ));
    notifyListeners();
    return merged;
  }

  /// How far this trip's purpose has already been claimed in its tax year
  /// before it, in the country's own unit. This is what makes the UK, Canadian
  /// and Australian thresholds behave like the law, not like a per-trip guess.
  double priorDistanceInUnit(Trip trip) {
    final country = countryByCode(trip.countryCode);
    final start = country.taxYearStart(trip.startAt);
    final end = country.taxYearEnd(trip.startAt);
    var total = 0.0;
    for (final t in trips) {
      if (t.id == trip.id) continue;
      if (t.countryCode != trip.countryCode) continue;
      if (t.purpose != trip.purpose) continue;
      if (t.startAt.isBefore(start) || t.startAt.isAfter(end)) continue;
      if (t.startAt.isAfter(trip.startAt)) continue;
      total += RateEngine.toUnit(t.effectiveKm, country.unit);
    }
    return total;
  }

  RateQuote quoteFor(Trip trip) => engine.quote(
        country: countryByCode(trip.countryCode),
        date: trip.startAt,
        purpose: trip.purpose,
        distanceKm: trip.effectiveKm,
        priorDistanceInUnit: priorDistanceInUnit(trip),
      );

  /// Claimable total for every trip in the given window.
  Map<String, double> totalsByCurrency(Iterable<Trip> selected) {
    final totals = <String, double>{};
    for (final t in selected) {
      final q = quoteFor(t);
      if (!q.claimable) continue;
      totals[q.currency] = (totals[q.currency] ?? 0) + q.amount;
    }
    return totals;
  }

  double distanceKmOf(Iterable<Trip> selected) =>
      selected.fold(0.0, (sum, t) => sum + t.effectiveKm);

  /// The distance to print for a set of trips, in the unit they share.
  ///
  /// Each trip keeps the number that was typed, so a range of trips recorded
  /// in the same unit adds those numbers up as they stand. A range that mixes
  /// units falls back to kilometres rather than adding miles to kilometres.
  ({double value, bool miles}) rangeDistance(Iterable<Trip> selected) {
    if (selected.isEmpty) return (value: 0.0, miles: false);
    final units = selected.map((t) => t.unit).toSet();
    if (units.length == 1) {
      final miles = units.first == unitMiles;
      return (
        value: selected.fold(0.0, (sum, t) => sum + t.effectiveDistance),
        miles: miles,
      );
    }
    return (value: selected.fold(0.0, (sum, t) => sum + t.effectiveKm), miles: false);
  }

  /// The unit a distance is shown in: the country's own, unless the user has
  /// overridden it.
  bool showMiles(String countryCode) => switch (settings.unitMode) {
        'mi' => true,
        'km' => false,
        _ => countryByCode(countryCode).unit == RateUnit.mile,
      };

  /// Whether a set of trips is read in miles: true only when every trip in it
  /// belongs to a country that reads miles. A mixed range falls back to
  /// kilometres, because one summary cannot carry two units.
  bool rangeUsesMiles(Iterable<Trip> selected) {
    var any = false;
    for (final t in selected) {
      any = true;
      if (!showMiles(t.countryCode)) return false;
    }
    return any;
  }

  /// A distance in the unit it is shown in, as a number, so the screen can
  /// print it with the reader's decimal separator.
  double distanceIn(double km, String countryCode) =>
      showMiles(countryCode) ? km / kmPerMile : km;

  String distanceText(double km, String countryCode) {
    if (showMiles(countryCode)) {
      return (km / kmPerMile).toStringAsFixed(1);
    }
    return km.toStringAsFixed(1);
  }
}

/// Handed down the tree so any screen can read the log without a global.
class AppScope extends InheritedNotifier<AppController> {
  const AppScope({super.key, required AppController controller, required super.child})
      : super(notifier: controller);

  static AppController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget');
    return scope!.notifier!;
  }
}

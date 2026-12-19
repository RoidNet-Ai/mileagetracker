import '../data/models.dart';

/// The Australian Taxation Office's logbook method, as its record-keeping
/// page states it (see `ato_logbook_method` in `lib/rates/sources.dart`).
///
/// The page asks for two things a plain trip list does not carry:
///   * for every work-related journey: the date, the odometer at the start and
///     at the end, the kilometres, the destination and the reason;
///   * for the logbook period itself: the odometer at its start and at its end,
///     the total kilometres, the work-related kilometres and the percentage.
///
/// This file holds the rule once, so the trip form, the report and the tests
/// cannot drift apart about what a complete journey is.
class AtoLogbook {
  const AtoLogbook._();

  /// The journeys the logbook has to describe in full. Under Australian law
  /// only travel in earning assessable income counts, so a personal trip is
  /// part of the distance but is not a journey the logbook itemises.
  static bool isWorkJourney(Purpose purpose) => purpose == Purpose.business;

  /// Which of the fields the ATO asks for are missing from this journey.
  /// Empty means the journey is complete; the keys are translation keys.
  static List<String> gaps(Trip trip) {
    if (trip.countryCode != 'AU') return const [];
    if (!isWorkJourney(trip.purpose)) return const [];
    final missing = <String>[];
    if (trip.toAddress.trim().isEmpty) missing.add('destination');
    if (trip.note.trim().isEmpty) missing.add('reason');
    if (trip.startOdometer == null) missing.add('odometerStart');
    if (trip.endOdometer == null) missing.add('odometerEnd');
    if (trip.effectiveDistance <= 0) missing.add('distance');
    return missing;
  }

  static bool isComplete(Trip trip) => gaps(trip).isEmpty;
}

/// What a period's record adds up to: the distance the meter covered, the
/// distance claimed for work, and the share between them.
///
/// When the meter's two readings are recorded the total comes from them, which
/// is what both the ATO logbook and the CRA record ask for; without them the
/// total falls back to the logged trips and the report says so rather than
/// presenting a guess as the meter's reading.
/// Whether a journey falls outside the period whose two odometer readings the
/// person recorded: by its date, or by either of its own readings. A log that
/// prints a journey outside its own period is a log an accountant will query,
/// so the app says so instead of printing it silently.
bool journeyOutsidePeriod(Trip trip, PeriodReading reading) {
  final day = DateTime(trip.startAt.year, trip.startAt.month, trip.startAt.day);
  final first = DateTime(reading.start.year, reading.start.month, reading.start.day);
  final last = DateTime(reading.end.year, reading.end.month, reading.end.day);
  if (day.isBefore(first) || day.isAfter(last)) return true;
  final low = reading.startOdometer;
  final high = reading.endOdometer;
  final start = trip.startOdometer;
  final end = trip.endOdometer;
  if (start != null && (start < low || start > high)) return true;
  if (end != null && (end < low || end > high)) return true;
  return false;
}

/// Whether a period is a full year, which is what the CRA calls the base year:
/// the logbook that sets the business use. A shorter period is a sample, which
/// the CRA accepts only against a base year and within 10 % of it.
bool isBaseYearPeriod(PeriodReading reading) {
  final months = (reading.end.year - reading.start.year) * 12 +
      (reading.end.month - reading.start.month) +
      1;
  return months >= 12;
}

class PeriodUse {
  const PeriodUse({
    required this.journeys,
    required this.workKm,
    required this.tripKm,
    required this.meterKm,
    required this.incompleteJourneys,
    this.outsidePeriodJourneys = 0,
  });

  final int journeys;
  final double workKm;
  final double tripKm;
  final double? meterKm;
  final int incompleteJourneys;

  /// Journeys that do not sit inside the recorded period, by date or by their
  /// own odometer readings.
  final int outsidePeriodJourneys;

  /// True when the period's total comes from the meter rather than the trips.
  bool get fromMeter => meterKm != null && meterKm! > 0;

  double get totalKm => fromMeter ? meterKm! : tripKm;

  double get businessUsePct =>
      totalKm <= 0 ? 0 : (workKm / totalKm * 100);
}

/// Adds up one country's journeys in a range against the period reading, when
/// one is recorded for that vehicle.
PeriodUse periodUse({
  required List<Trip> trips,
  required String countryCode,
  PeriodReading? reading,
}) {
  final inCountry =
      trips.where((t) => t.countryCode == countryCode).toList(growable: false);
  // The period's own figures are the journeys that belong to the period. A
  // journey the page has just flagged as outside it cannot also be counted
  // into the period's distance, or the flag and the percentage would disagree.
  final inside = reading == null
      ? inCountry
      : inCountry
          .where((t) => !journeyOutsidePeriod(t, reading))
          .toList(growable: false);
  final work = inside
      .where((t) => AtoLogbook.isWorkJourney(t.purpose))
      .toList(growable: false);
  return PeriodUse(
    journeys: work.length,
    workKm: work.fold<double>(0, (sum, t) => sum + t.effectiveKm),
    tripKm: inside.fold<double>(0, (sum, t) => sum + t.effectiveKm),
    meterKm: reading?.distanceKm,
    incompleteJourneys: work.where((t) => !AtoLogbook.isComplete(t)).length,
    outsidePeriodJourneys: reading == null
        ? 0
        : inCountry.where((t) => journeyOutsidePeriod(t, reading)).length,
  );
}

/// The vehicles whose period reading has to be enterable, decided by the
/// jurisdiction rather than by whether a trip happens to exist.
///
/// A Canadian vehicle needs its two readings whether or not the log holds a
/// trip yet: an empty range is exactly the case where the person still has to
/// record the meter, and gating the field on a trip made it unreachable.
List<Vehicle> periodReadingVehicles({
  required List<Vehicle> vehicles,
  required List<Trip> trips,
  required Set<String> countries,
}) {
  final ids = <String>{};
  for (final v in vehicles) {
    if (countries.contains(v.countryCode)) ids.add(v.id);
  }
  for (final t in trips) {
    if (countries.contains(t.countryCode)) ids.add(t.vehicleId);
  }
  return vehicles.where((v) => ids.contains(v.id)).toList(growable: false);
}

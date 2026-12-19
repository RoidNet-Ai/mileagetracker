import '../data/models.dart';
import 'rate_data.dart';

// One mile in kilometres lives beside the models, because a trip converts its
// own typed distance with it; it is re-exported here for the callers that
// already import this file for the engine.
export '../data/models.dart' show kmPerMile;

/// One slice of a claim: how far at what rate.
class QuotePart {
  const QuotePart({
    required this.distance,
    required this.rate,
    required this.amount,
    this.upTo,
  });
  final double distance;
  final double rate;
  final double amount;
  final double? upTo;
}

/// Why a quote is zero, when it is. Each value is a translation key.
class QuoteReason {
  static const personal = 'quotePersonal';
  static const noPerUnitRate = 'quoteNoRate';
  static const noRateForDate = 'quoteNoDate';
  static const noRateForPurpose = 'quoteNoPurpose';
  static const capReached = 'quoteCapReached';
  static const noDistance = 'quoteNoDistance';
}

class RateQuote {
  const RateQuote({
    required this.amount,
    required this.currency,
    required this.claimable,
    required this.parts,
    required this.distanceInUnit,
    required this.unit,
    this.period,
    this.sourceId,
    this.reasonKey,
  });

  final double amount;
  final String currency;
  final bool claimable;
  final List<QuotePart> parts;

  /// The distance after conversion into the country's own unit.
  final double distanceInUnit;
  final RateUnit unit;
  final RatePeriod? period;
  final String? sourceId;
  final String? reasonKey;
}

/// Turns a distance into the amount a country's published rate allows.
///
/// The engine knows four things the incumbents get wrong: a rate can change
/// inside a year (the US did, on 1 July 2026), a threshold is counted over a
/// tax year that does not always start in January (the UK's starts on 6 April,
/// Australia's on 1 July), a threshold is per year across every vehicle rather
/// than per trip, and one of the six countries has no per-kilometre rate at all.
class RateEngine {
  const RateEngine();

  static double toUnit(double km, RateUnit unit) =>
      unit == RateUnit.mile ? km / kmPerMile : km;

  static double fromUnit(double value, RateUnit unit) =>
      unit == RateUnit.mile ? value * kmPerMile : value;

  /// [priorDistanceInUnit] is how far the same purpose has already been
  /// claimed in this tax year, in the country's unit, before this trip.
  RateQuote quote({
    required CountryRates country,
    required DateTime date,
    required Purpose purpose,
    required double distanceKm,
    double priorDistanceInUnit = 0,
  }) {
    final distance = toUnit(distanceKm, country.unit);
    RateQuote zero(String reason) => RateQuote(
          amount: 0,
          currency: country.currency,
          claimable: false,
          parts: const [],
          distanceInUnit: distance,
          unit: country.unit,
          reasonKey: reason,
        );

    if (purpose == Purpose.personal) return zero(QuoteReason.personal);
    if (!country.hasPerUnitRate) return zero(QuoteReason.noPerUnitRate);
    if (distance <= 0) return zero(QuoteReason.noDistance);

    final period = country.periodFor(date);
    if (period == null) return zero(QuoteReason.noRateForDate);

    final tiers = period.rates[purpose];
    if (tiers == null || tiers.isEmpty) return zero(QuoteReason.noRateForPurpose);

    var remaining = distance;
    var reason = '';

    final cap = period.annualCap;
    if (cap != null) {
      final allowed = cap - priorDistanceInUnit;
      if (allowed <= 0) {
        return RateQuote(
          amount: 0,
          currency: country.currency,
          claimable: false,
          parts: const [],
          distanceInUnit: distance,
          unit: country.unit,
          period: period,
          sourceId: period.sourceId,
          reasonKey: QuoteReason.capReached,
        );
      }
      if (remaining > allowed) {
        remaining = allowed;
        reason = QuoteReason.capReached;
      }
    }

    final parts = <QuotePart>[];
    var cursor = priorDistanceInUnit < 0 ? 0 : priorDistanceInUnit;
    for (final tier in tiers) {
      if (remaining <= 0) break;
      final ceiling = tier.upTo;
      double take;
      if (ceiling == null) {
        take = remaining;
      } else {
        final room = ceiling - cursor;
        if (room <= 0) {
          cursor = ceiling;
          continue;
        }
        take = remaining < room ? remaining : room;
      }
      final amount = take * tier.rate;
      parts.add(QuotePart(
        distance: take,
        rate: tier.rate,
        amount: amount,
        upTo: ceiling,
      ));
      cursor += take;
      remaining -= take;
    }

    final total = parts.fold<double>(0, (sum, p) => sum + p.amount);
    return RateQuote(
      amount: (total * 100).roundToDouble() / 100,
      currency: country.currency,
      claimable: true,
      parts: parts,
      distanceInUnit: distance,
      unit: country.unit,
      period: period,
      sourceId: period.sourceId,
      reasonKey: reason.isEmpty ? null : reason,
    );
  }
}

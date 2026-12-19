import '../data/models.dart';

enum RateUnit { mile, kilometre }

/// One band of a rate: up to a distance (in the country's own unit), or
/// unlimited when [upTo] is null.
class Tier {
  const Tier({this.upTo, required this.rate});
  final double? upTo;
  final double rate;
}

/// A rate that applied between two dates. [to] is inclusive; null means the
/// rate is still in force.
class RatePeriod {
  const RatePeriod({
    required this.id,
    required this.label,
    required this.from,
    required this.to,
    required this.rates,
    required this.sourceId,
    this.annualCap,
    this.noteKey,
  });

  final String id;
  final String label;
  final DateTime from;
  final DateTime? to;
  final Map<Purpose, List<Tier>> rates;
  final String sourceId;

  /// A hard ceiling on the distance that can be claimed in a tax year under
  /// this method, in the country's own unit (Australia's 5,000 km).
  final double? annualCap;
  final String? noteKey;

  bool covers(DateTime date) {
    final d = DateTime(date.year, date.month, date.day);
    if (d.isBefore(DateTime(from.year, from.month, from.day))) return false;
    final end = to;
    if (end != null && d.isAfter(DateTime(end.year, end.month, end.day))) {
      return false;
    }
    return true;
  }
}

/// A rule of law that has no per-kilometre rate but still decides what a
/// driver can claim. Turkey is the country in this build where that is the
/// whole story.
class LawNote {
  const LawNote({required this.key, required this.sourceId, this.values = const []});
  final String key;
  final String sourceId;
  final List<String> values;
}

/// How long the law says the record has to be kept, and from when.
///
/// A mileage log is evidence, and every one of these countries sets a period
/// during which the tax office may ask for it. The app states the period and
/// the moment it starts from, with the document it was read from, because a
/// reminder with no source is a guess with a number on it.
class RetentionRule {
  const RetentionRule({
    required this.years,
    required this.fromKey,
    required this.sourceId,
    this.extraKey,
  });

  final int years;

  /// A translation key naming the moment the period runs from.
  final String fromKey;
  final String sourceId;

  /// A second sentence, for a country that keeps one part of the record
  /// longer than the rest.
  final String? extraKey;
}

/// A money limit set by law, in the country's currency.
class MoneyCap {
  const MoneyCap({required this.key, required this.amount, required this.currency});
  final String key;
  final double amount;
  final String currency;
}

class CountryRates {
  const CountryRates({
    required this.code,
    required this.nameKey,
    required this.unit,
    required this.currency,
    required this.authority,
    required this.authorityUrl,
    required this.periods,
    required this.taxYearStartMonth,
    required this.taxYearStartDay,
    this.notes = const [],
    this.caps = const [],
    this.hasPerUnitRate = true,
    this.retention,
  });

  /// ISO 3166-1 alpha-2.
  final String code;
  final String nameKey;
  final RateUnit unit;
  final String currency;
  final String authority;
  final String authorityUrl;
  final List<RatePeriod> periods;

  /// The day the country's tax year starts, which is what the tier thresholds
  /// and the annual caps are counted from: 1 January in the US, Canada and
  /// Germany, 6 April in the UK, 1 July in Australia.
  final int taxYearStartMonth;
  final int taxYearStartDay;
  final List<LawNote> notes;
  final List<MoneyCap> caps;
  final bool hasPerUnitRate;

  /// How long the record must be kept, where the country publishes it. Null
  /// means the rule was not established from an official source, and the app
  /// says nothing rather than guessing.
  final RetentionRule? retention;

  RatePeriod? periodFor(DateTime date) {
    for (final p in periods) {
      if (p.covers(date)) return p;
    }
    return null;
  }

  /// The first day of the tax year that [date] falls in.
  DateTime taxYearStart(DateTime date) {
    final d = DateTime(date.year, date.month, date.day);
    final start = DateTime(date.year, taxYearStartMonth, taxYearStartDay);
    return d.isBefore(start) ? DateTime(date.year - 1, taxYearStartMonth, taxYearStartDay) : start;
  }

  DateTime taxYearEnd(DateTime date) {
    final start = taxYearStart(date);
    return DateTime(start.year + 1, start.month, start.day)
        .subtract(const Duration(days: 1));
  }
}

DateTime _d(int y, int m, int day) => DateTime(y, m, day);

const Map<Purpose, List<Tier>> _usH1 = {
  Purpose.business: [Tier(rate: 0.725)],
  Purpose.medical: [Tier(rate: 0.205)],
  Purpose.moving: [Tier(rate: 0.205)],
  Purpose.charity: [Tier(rate: 0.14)],
};

const Map<Purpose, List<Tier>> _usH2 = {
  Purpose.business: [Tier(rate: 0.76)],
  Purpose.medical: [Tier(rate: 0.235)],
  Purpose.moving: [Tier(rate: 0.235)],
  Purpose.charity: [Tier(rate: 0.14)],
};

const Map<Purpose, List<Tier>> _uk2026 = {
  Purpose.business: [Tier(upTo: 10000, rate: 0.55), Tier(rate: 0.25)],
  Purpose.commute: [Tier(upTo: 10000, rate: 0.55), Tier(rate: 0.25)],
};

const Map<Purpose, List<Tier>> _uk2011 = {
  Purpose.business: [Tier(upTo: 10000, rate: 0.45), Tier(rate: 0.25)],
  Purpose.commute: [Tier(upTo: 10000, rate: 0.45), Tier(rate: 0.25)],
};

const Map<Purpose, List<Tier>> _ca2026 = {
  Purpose.business: [Tier(upTo: 5000, rate: 0.73), Tier(rate: 0.67)],
  Purpose.medical: [Tier(upTo: 5000, rate: 0.73), Tier(rate: 0.67)],
  Purpose.moving: [Tier(upTo: 5000, rate: 0.73), Tier(rate: 0.67)],
};

const Map<Purpose, List<Tier>> _ca2025 = {
  Purpose.business: [Tier(upTo: 5000, rate: 0.72), Tier(rate: 0.66)],
  Purpose.medical: [Tier(upTo: 5000, rate: 0.72), Tier(rate: 0.66)],
  Purpose.moving: [Tier(upTo: 5000, rate: 0.72), Tier(rate: 0.66)],
};

/// Australia pays the cents per kilometre rate for work-related kilometres
/// only. A medical or moving trip is not a work-related car expense there, so
/// it gets no rate rather than a borrowed one.
const Map<Purpose, List<Tier>> _au2026 = {
  Purpose.business: [Tier(rate: 0.91)],
};

const Map<Purpose, List<Tier>> _au2024 = {
  Purpose.business: [Tier(rate: 0.88)],
};

const Map<Purpose, List<Tier>> _de2026 = {
  Purpose.business: [Tier(rate: 0.30)],
  Purpose.commute: [Tier(rate: 0.38)],
  Purpose.medical: [Tier(rate: 0.30)],
};

const Map<Purpose, List<Tier>> _de2024 = {
  Purpose.business: [Tier(rate: 0.30)],
  Purpose.commute: [Tier(upTo: 20, rate: 0.30), Tier(rate: 0.38)],
  Purpose.medical: [Tier(rate: 0.30)],
};

const Map<Purpose, List<Tier>> _de2021 = {
  Purpose.business: [Tier(rate: 0.30)],
  Purpose.commute: [Tier(upTo: 20, rate: 0.30), Tier(rate: 0.35)],
  Purpose.medical: [Tier(rate: 0.30)],
};

final List<CountryRates> allCountries = [
  CountryRates(
    code: 'US',
    nameKey: 'countryUS',
    unit: RateUnit.mile,
    currency: 'USD',
    authority: 'Internal Revenue Service',
    authorityUrl: 'https://www.irs.gov/tax-professionals/standard-mileage-rates',
    taxYearStartMonth: 1,
    taxYearStartDay: 1,
    retention: RetentionRule(
      years: 3,
      fromKey: 'retainUsFrom',
      sourceId: 'irs_record_retention',
    ),
    notes: const [
      LawNote(key: 'noteUsMidYear', sourceId: 'irs_announcement_2026_11'),
      LawNote(key: 'noteUsCharity', sourceId: 'irs_standard_mileage_rates'),
      LawNote(key: 'noteUsMoving', sourceId: 'irs_standard_mileage_rates'),
    ],
    periods: [
      RatePeriod(
        id: 'us_2026_h1',
        label: '2026-01-01 to 2026-06-30',
        from: _d(2026, 1, 1),
        to: _d(2026, 6, 30),
        rates: _usH1,
        sourceId: 'irs_standard_mileage_rates',
        noteKey: 'periodUsH1',
      ),
      RatePeriod(
        id: 'us_2026_h2',
        label: '2026-07-01 to 2026-12-31',
        from: _d(2026, 7, 1),
        to: _d(2026, 12, 31),
        rates: _usH2,
        sourceId: 'irs_announcement_2026_11',
        noteKey: 'periodUsH2',
      ),
    ],
  ),
  CountryRates(
    code: 'GB',
    nameKey: 'countryGB',
    unit: RateUnit.mile,
    currency: 'GBP',
    authority: 'HM Revenue & Customs',
    authorityUrl:
        'https://www.gov.uk/government/publications/rates-and-allowances-travel-mileage-and-fuel-allowances/travel-mileage-and-fuel-rates-and-allowances',
    taxYearStartMonth: 4,
    taxYearStartDay: 6,
    retention: RetentionRule(
      years: 5,
      fromKey: 'retainGbFrom',
      sourceId: 'govuk_record_retention',
    ),
    notes: const [
      LawNote(key: 'noteUkTaxYear', sourceId: 'govuk_travel_mileage_rates'),
      LawNote(key: 'noteUkSelfEmployed', sourceId: 'govuk_increasing_mileage_rates'),
    ],
    periods: [
      RatePeriod(
        id: 'gb_2011_2026',
        label: '2011-04-06 to 2026-04-05',
        from: _d(2011, 4, 6),
        to: _d(2026, 4, 5),
        rates: _uk2011,
        sourceId: 'govuk_travel_mileage_rates',
      ),
      RatePeriod(
        id: 'gb_2026_2027',
        label: '2026-04-06 to 2027-04-05',
        from: _d(2026, 4, 6),
        to: _d(2027, 4, 5),
        rates: _uk2026,
        sourceId: 'govuk_travel_mileage_rates',
        noteKey: 'periodUkRaised',
      ),
    ],
  ),
  CountryRates(
    code: 'CA',
    nameKey: 'countryCA',
    unit: RateUnit.kilometre,
    currency: 'CAD',
    authority: 'Canada Revenue Agency',
    authorityUrl:
        'https://www.canada.ca/en/revenue-agency/services/tax/businesses/topics/payroll/benefits-allowances/automobile/automobile-motor-vehicle-allowances.html',
    taxYearStartMonth: 1,
    taxYearStartDay: 1,
    retention: RetentionRule(
      years: 6,
      fromKey: 'retainCaFrom',
      sourceId: 'cra_motor_vehicle_records',
      extraKey: 'retainCaLogbook',
    ),
    notes: const [
      LawNote(key: 'noteCaTerritories', sourceId: 'finance_canada_2026_automobile'),
      LawNote(key: 'noteCaThreshold', sourceId: 'cra_automobile_allowances'),
      LawNote(key: 'noteCaBaseYear', sourceId: 'cra_motor_vehicle_records'),
    ],
    periods: [
      RatePeriod(
        id: 'ca_2025',
        label: '2025-01-01 to 2025-12-31',
        from: _d(2025, 1, 1),
        to: _d(2025, 12, 31),
        rates: _ca2025,
        sourceId: 'cra_automobile_allowances',
      ),
      RatePeriod(
        id: 'ca_2026',
        label: '2026-01-01 to 2026-12-31',
        from: _d(2026, 1, 1),
        to: _d(2026, 12, 31),
        rates: _ca2026,
        sourceId: 'finance_canada_2026_automobile',
      ),
    ],
  ),
  CountryRates(
    code: 'AU',
    nameKey: 'countryAU',
    unit: RateUnit.kilometre,
    currency: 'AUD',
    authority: 'Australian Taxation Office',
    authorityUrl:
        'https://www.ato.gov.au/individuals-and-families/income-deductions-offsets-and-records/deductions-you-can-claim/work-related-deductions/cars-transport-and-travel/motor-vehicle-and-car-expenses/expenses-for-a-car-you-own-or-lease/cents-per-kilometre-method',
    taxYearStartMonth: 7,
    taxYearStartDay: 1,
    retention: RetentionRule(
      years: 5,
      fromKey: 'retainAuFrom',
      sourceId: 'ato_logbook_method',
    ),
    notes: const [
      LawNote(key: 'noteAuCap', sourceId: 'ato_cents_per_km'),
      LawNote(key: 'noteAuIncomeYear', sourceId: 'ato_li_2026_19'),
      LawNote(key: 'noteAuLogbook', sourceId: 'ato_logbook_method'),
    ],
    periods: [
      RatePeriod(
        id: 'au_2024_2026',
        label: '2024-07-01 to 2026-06-30',
        from: _d(2024, 7, 1),
        to: _d(2026, 6, 30),
        rates: _au2024,
        sourceId: 'ato_cents_per_km',
        annualCap: 5000,
      ),
      RatePeriod(
        id: 'au_2026_2027',
        label: '2026-07-01 to 2027-06-30',
        from: _d(2026, 7, 1),
        to: _d(2027, 6, 30),
        rates: _au2026,
        sourceId: 'ato_li_2026_19',
        annualCap: 5000,
        noteKey: 'periodAuRaised',
      ),
    ],
  ),
  CountryRates(
    code: 'DE',
    nameKey: 'countryDE',
    unit: RateUnit.kilometre,
    currency: 'EUR',
    authority: 'Bundesministerium der Finanzen',
    authorityUrl: 'https://ao.bundesfinanzministerium.de/lsth/2026/B-Anhaenge/Anhang-14/inhalt.html',
    taxYearStartMonth: 1,
    taxYearStartDay: 1,
    notes: const [
      LawNote(key: 'noteDeTwoRates', sourceId: 'bmf_lsth_2026_anhang14'),
      LawNote(key: 'noteDeOneWay', sourceId: 'bmf_lsth_2026_anhang14'),
      LawNote(key: 'noteDeCeiling', sourceId: 'bmf_lsth_2026_overview'),
    ],
    periods: [
      RatePeriod(
        id: 'de_2021_2023',
        label: '2021-01-01 to 2023-12-31',
        from: _d(2021, 1, 1),
        to: _d(2023, 12, 31),
        rates: _de2021,
        sourceId: 'bmf_lsth_2026_anhang14',
      ),
      RatePeriod(
        id: 'de_2024_2025',
        label: '2024-01-01 to 2025-12-31',
        from: _d(2024, 1, 1),
        to: _d(2025, 12, 31),
        rates: _de2024,
        sourceId: 'bmf_lsth_2026_anhang14',
      ),
      RatePeriod(
        id: 'de_2026',
        label: 'from 2026-01-01',
        from: _d(2026, 1, 1),
        to: null,
        rates: _de2026,
        sourceId: 'bmf_lsth_2026_anhang14',
        noteKey: 'periodDeFlat',
      ),
    ],
  ),
  CountryRates(
    code: 'TR',
    nameKey: 'countryTR',
    unit: RateUnit.kilometre,
    currency: 'TRY',
    authority: 'Gelir İdaresi Başkanlığı',
    authorityUrl:
        'https://cdn.gib.gov.tr/api/gibportal-file/file/getFileResources?objectKey=arsiv%2Fyardim-kaynaklar%2Finfografikler%2Fpdfs%2Fbin_oto_gid_ve_amor_ver_mat_indirilmesi.pdf',
    taxYearStartMonth: 1,
    taxYearStartDay: 1,
    hasPerUnitRate: false,
    retention: RetentionRule(
      years: 5,
      fromKey: 'retainTrFrom',
      sourceId: 'vuk_253',
    ),
    notes: const [
      LawNote(key: 'noteTrNoRate', sourceId: 'gvk_40_68'),
      // The 70% limit is in the statute itself (GVK 40/5 and 68/5); the
      // tebliğ only restates the money amounts each year.
      LawNote(key: 'noteTrSeventy', sourceId: 'gvk_40_68'),
      LawNote(key: 'noteTrRent', sourceId: 'gib_332_gvk_teblig'),
      LawNote(key: 'noteTrVat', sourceId: 'gib_332_gvk_teblig'),
    ],
    caps: const [
      MoneyCap(key: 'capTrRent', amount: 46000, currency: 'TRY'),
      MoneyCap(key: 'capTrVat', amount: 1200000, currency: 'TRY'),
      MoneyCap(key: 'capTrDepreciation', amount: 1380000, currency: 'TRY'),
      MoneyCap(key: 'capTrDepreciationVat', amount: 2600000, currency: 'TRY'),
    ],
    periods: const [],
  ),
];

CountryRates countryByCode(String code) =>
    allCountries.firstWhere((c) => c.code == code, orElse: () => allCountries.first);

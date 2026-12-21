/// One published document, and what it is here to prove. Every rate in this
/// app points at one of these, and the Sources screen shows the list verbatim:
/// publisher, document, address, the date it was read, and the sentence it
/// establishes. Nothing in this app comes from a blog, a competitor's help
/// page or a model's memory.
class RateSource {
  const RateSource({
    required this.id,
    required this.publisher,
    required this.title,
    required this.url,
    required this.docRef,
    required this.retrievedOn,
    required this.establishes,
    this.language = 'en',
  });

  final String id;
  final String publisher;
  final String title;
  final String url;

  /// The document reference as the publisher prints it: an announcement
  /// number, a gazette issue, a section of a statute.
  final String docRef;
  final String retrievedOn;

  /// What this document establishes, in one sentence, in English. It is the
  /// claim the app is making, and it is checked against the document.
  final String establishes;

  /// The language the document is published in.
  final String language;
}

const String _retrieved = '2026-12-18';

/// The documents read again while the country rules were checked, so their
/// date says when the sentence beside it was last verified against the page.
const String _readToday = '2026-12-19';

const List<RateSource> allSources = [
  // United States
  RateSource(
    id: 'irs_standard_mileage_rates',
    publisher: 'Internal Revenue Service',
    title: 'Standard mileage rates',
    url: 'https://www.irs.gov/tax-professionals/standard-mileage-rates',
    docRef: 'IRS page, table "Mileage rates for all years" (sources IR-2026-29 and IR-2025-128)',
    retrievedOn: _retrieved,
    establishes:
        'Business 76 cents a mile from 1 July 2026 and 72.5 cents from 1 January 2026; medical and moving 23.5 and 20.5 cents; charity 14 cents.',
  ),
  RateSource(
    id: 'irs_announcement_2026_11',
    publisher: 'Internal Revenue Service',
    title: 'Announcement 2026-11, 2026-29 I.R.B. 49: revised optional standard mileage rates',
    url: 'https://www.irs.gov/pub/irs-irbs/irb26-29.pdf',
    docRef: 'Announcement 2026-11, modifying Notice 2026-10',
    retrievedOn: _retrieved,
    establishes:
        'The 2026 business rate rises from 72.5 to 76 cents a mile for travel on or after 1 July 2026, because of fuel costs; medical and moving rise from 20.5 to 23.5 cents.',
  ),

  // United Kingdom
  RateSource(
    id: 'govuk_travel_mileage_rates',
    publisher: 'HM Revenue & Customs (GOV.UK)',
    title: 'Travel: mileage and fuel rates and allowances',
    url:
        'https://www.gov.uk/government/publications/rates-and-allowances-travel-mileage-and-fuel-allowances/travel-mileage-and-fuel-rates-and-allowances',
    docRef: 'GOV.UK publication, updated 21 May 2026',
    retrievedOn: _retrieved,
    establishes:
        'Approved mileage rates for 2026 to 2027 are 55p for the first 10,000 business miles and 25p after that; motorcycles 24p, bicycles 20p, passenger payments 5p.',
  ),
  RateSource(
    id: 'govuk_increasing_mileage_rates',
    publisher: 'HM Revenue & Customs (GOV.UK)',
    title: 'Increasing mileage rates',
    url:
        'https://www.gov.uk/government/publications/increase-to-approved-mileage-allowance-payments-amaps-and-self-employed-simplified-mileage-rates/increasing-mileage-rates',
    docRef: 'Policy paper, published 17 June 2026; Taxation (Energy and Vehicles) Act 2026, section 2',
    retrievedOn: _retrieved,
    establishes:
        'The cars and vans rate rises from 45p to 55p for the first 10,000 miles, retrospectively from 6 April 2026, and the same simplified mileage rates apply to the self-employed.',
  ),

  // Canada
  RateSource(
    id: 'cra_automobile_allowances',
    publisher: 'Canada Revenue Agency',
    title: 'Automobile or motor vehicle benefits: allowances or reimbursements for the use of their own vehicle',
    url:
        'https://www.canada.ca/en/revenue-agency/services/tax/businesses/topics/payroll/benefits-allowances/automobile/automobile-motor-vehicle-allowances.html',
    docRef: 'CRA page, "Prescribed per-kilometre rates", section 7306 of the Income Tax Regulations',
    retrievedOn: _retrieved,
    establishes:
        'For 2026 the reasonable per-kilometre rates are 73 cents for the first 5,000 km and 67 cents after that, and 77 and 71 cents in the territories.',
  ),
  RateSource(
    id: 'finance_canada_2026_automobile',
    publisher: 'Department of Finance Canada',
    title: 'Government announces the 2026 automobile deduction limits and expense benefit rates for businesses',
    url:
        'https://www.canada.ca/en/department-finance/news/2026/01/government-announces-the-2026-automobile-deduction-limits-and-expense-benefit-rates-for-businesses.html',
    docRef: 'News release, 14 January 2026',
    retrievedOn: _retrieved,
    establishes:
        'From 1 January 2026 the tax-exempt allowance limit is 73 cents for the first 5,000 km and 67 cents after, and 77 and 71 cents in the territories.',
  ),

  // Australia
  RateSource(
    id: 'ato_cents_per_km',
    publisher: 'Australian Taxation Office',
    title: 'Cents per kilometre method',
    url:
        'https://www.ato.gov.au/individuals-and-families/income-deductions-offsets-and-records/deductions-you-can-claim/work-related-deductions/cars-transport-and-travel/motor-vehicle-and-car-expenses/expenses-for-a-car-you-own-or-lease/cents-per-kilometre-method',
    docRef: 'ATO page, last updated 12 August 2026',
    retrievedOn: _readToday,
    establishes:
        'The rate is 91 cents a kilometre for 2026-27 and 88 cents for 2024-25 and 2025-26, it pays for work-related kilometres only, and the claim stops at 5,000 work-related kilometres per car per year.',
  ),
  RateSource(
    id: 'ato_logbook_method',
    publisher: 'Australian Taxation Office',
    title: 'Logbook method',
    url:
        'https://www.ato.gov.au/individuals-and-families/income-deductions-offsets-and-records/deductions-you-can-claim/work-related-deductions/cars-transport-and-travel/motor-vehicle-and-car-expenses/expenses-for-a-car-you-own-or-lease/logbook-method',
    docRef: 'ATO page, last updated 12 June 2026',
    retrievedOn: _readToday,
    establishes:
        'A logbook must cover at least 12 continuous weeks and record, for every work-related journey, the reason and purpose as well as the destination, the odometer reading at the start and end, and the total kilometres; and it must record the odometer at the start and end of the logbook period and the kilometres travelled in it.',
  ),
  RateSource(
    id: 'ato_li_2026_19',
    publisher: 'Australian Taxation Office',
    title:
        'Income Tax Assessment (Cents per Kilometre Deduction Rate for Car Expenses) Determination 2026 (LI 2026/19)',
    url: 'https://www.ato.gov.au/law/view/view.htm?docid=OPS%2FLI202619%2F00001',
    docRef: 'F2026L00785, registered 23 June 2026, commencing 1 July 2026',
    retrievedOn: _retrieved,
    establishes:
        'The cents per kilometre rate for cars for the income year starting 1 July 2026 is 91 cents a kilometre.',
  ),

  // Germany
  RateSource(
    id: 'bmf_lsth_2026_anhang14',
    publisher: 'Bundesministerium der Finanzen',
    title: 'Lohnsteuer-Handbuch 2026, Anhang 14: Entfernungspauschalen',
    url: 'https://ao.bundesfinanzministerium.de/lsth/2026/B-Anhaenge/Anhang-14/inhalt.html',
    docRef: 'BMF LStH 2026, Anhang 14, Rz. 6-9',
    retrievedOn: _readToday,
    language: 'de',
    establishes:
        'From 1 January 2026 the Entfernungspauschale is 0.38 euro for every kilometre from the first one, without the time limit; for 2024 to 2026 the earlier rule was 0.30 euro to 20 km and 0.38 euro beyond.',
  ),
  RateSource(
    id: 'bmf_lsth_2026_overview',
    publisher: 'Bundesministerium der Finanzen',
    title: 'Uebersicht ueber Zahlen zur Lohnsteuer 2026',
    url:
        'https://ao.bundesfinanzministerium.de/lsth/2026/tabellarische-Uebersicht/Anlage-tabellarische-%C3%9Cbersicht.pdf?__blob=publicationFile&v=5',
    docRef: 'BMF, tabellarische Uebersicht 2026, Reisekosten and Entfernungspauschale rows',
    retrievedOn: _readToday,
    language: 'de',
    establishes:
        'Business travel by car is 0.30 euro a kilometre and by another motor vehicle 0.20 euro; the Entfernungspauschale is 0.38 euro a kilometre with a 4,500 euro ceiling where no car is used.',
  ),

  // Record retention, per authority. A mileage log is evidence, so how long it
  // has to be kept is part of the rule the app claims to follow.
  RateSource(
    id: 'irs_record_retention',
    publisher: 'Internal Revenue Service',
    title: 'How long should I keep records?',
    url: 'https://www.irs.gov/businesses/small-businesses-self-employed/how-long-should-i-keep-records',
    docRef: 'IRS page, "Period of limitations that apply to income tax returns", item 1',
    retrievedOn: _readToday,
    establishes:
        'Records supporting a deduction on a return are kept for 3 years after the return is filed, unless one of the longer periods in items 2 to 7 applies.',
  ),
  RateSource(
    id: 'govuk_record_retention',
    publisher: 'HM Revenue & Customs (GOV.UK)',
    title: 'Business records if you are self-employed: how long to keep your records',
    url: 'https://www.gov.uk/self-employed-records/how-long-to-keep-your-records',
    docRef: 'GOV.UK guide, "How long to keep your records"',
    retrievedOn: _readToday,
    establishes:
        'Records are kept for at least 5 years after the 31 January submission deadline of the relevant tax year.',
  ),
  RateSource(
    id: 'cra_motor_vehicle_records',
    publisher: 'Canada Revenue Agency',
    title: 'Motor vehicle records',
    url:
        'https://www.canada.ca/en/revenue-agency/services/tax/businesses/topics/sole-proprietorships-partnerships/business-expenses/motor-vehicle-expenses/motor-vehicle-records.html',
    docRef: 'CRA page, "Full logbook" and "Simplified logbook"',
    retrievedOn: _readToday,
    establishes:
        'A full logbook for one complete year sets the base year; later years may use a three-month sample while the business use stays within 10% of the base year, and the logbook for the full 12 months is kept for six years from the end of the tax year in which it was last used to establish business use.',
  ),
  RateSource(
    id: 'vuk_253',
    publisher: 'Gelir İdaresi Başkanlığı (mevzuat.gov.tr)',
    title: 'Vergi Usul Kanunu, madde 253: defter ve vesikaları muhafaza',
    url: 'https://www.mevzuat.gov.tr/MevzuatMetin/1.4.213.htm',
    docRef: '213 sayılı Vergi Usul Kanunu, md. 253',
    retrievedOn: _readToday,
    language: 'tr',
    establishes:
        'Books and the documents in the third part of the law are kept for five years, starting from the calendar year that follows the year they belong to.',
  ),

  // Turkey
  RateSource(
    id: 'gib_332_gvk_teblig',
    publisher: 'Gelir İdaresi Başkanlığı',
    title: 'Gelir Vergisi Genel Tebliği (Seri No: 332)',
    url:
        'https://cdn.gib.gov.tr/api/gibportal-file/file/getFileResources?objectKey=arsiv%2Fyardim-kaynaklar%2Finfografikler%2Fpdfs%2Fbin_oto_gid_ve_amor_ver_mat_indirilmesi.pdf',
    docRef: 'Resmî Gazete 31.12.2025, sayı 33124 (5. mükerrer); GİB infographic "Binek otomobillerin giderleri ve amortismanlarının vergi matrahından indirilmesi"',
    retrievedOn: _readToday,
    language: 'tr',
    establishes:
        'For 2026: 70% of the running expenses of a passenger car can be claimed, monthly rent can be claimed up to 46,000 lira excluding VAT, and the depreciation base is capped at 1,380,000 and 2,600,000 lira.',
  ),
  RateSource(
    id: 'gvk_40_68',
    publisher: 'Gelir İdaresi Başkanlığı',
    title: 'Gelir Vergisi Kanunu, maddeler 40 ve 68',
    url: 'https://www.mevzuat.gov.tr/mevzuat?MevzuatNo=193&MevzuatTur=1&MevzuatTertip=5',
    docRef: '193 sayılı Gelir Vergisi Kanunu, md. 40/1-5 ve 68/1-5',
    retrievedOn: _readToday,
    language: 'tr',
    establishes:
        'Vehicle expenses can be claimed for commercial and professional earnings only within the limits the law sets for passenger cars.',
  ),
];

RateSource sourceById(String id) =>
    allSources.firstWhere((s) => s.id == id, orElse: () => allSources.first);

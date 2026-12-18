# What each country's authority requires of a mileage log

The rule for this app: no line of copy, no field on a report and no feature is
added unless the authority of that country says it. Each row carries the
document, the date it was read, and the address. Rows are filled only from the
authority's own page, never from an accountant's summary.

Read on 2026-12-18. Where a page returned nothing to a plain fetcher it was
opened in a browser the same day and read there; the row does not change
because the route did.

## Record retention

| Country | Authority | How long | Source |
| --- | --- | --- | --- |
| United States | Internal Revenue Service | 3 years from filing; 6 years where income is under-reported by more than 25%; indefinitely if no return was filed or the return was fraudulent | https://www.irs.gov/businesses/small-businesses-self-employed/how-long-should-i-keep-records (page updated 30 June 2026) |
| United Kingdom | HM Revenue & Customs | At least 5 years after the 31 January submission deadline of the tax year; 15 months after filing where the return is more than 4 years late | https://www.gov.uk/self-employed-records/how-long-to-keep-your-records |
| Canada | Canada Revenue Agency | Six years from the end of the last tax year the records relate to; six years from filing if the return was late; longer where an objection or appeal is open. A logbook kept for a full 12-month period must be kept six years from the end of the tax year for which it is last used | https://www.canada.ca/en/revenue-agency/services/tax/businesses/topics/keeping-records/where-keep-your-records-long-request-permission-destroy-them-early.html and https://www.canada.ca/en/revenue-agency/services/tax/businesses/topics/sole-proprietorships-partnerships/business-expenses/motor-vehicle-expenses/motor-vehicle-records.html (page dated 31 August 2026) |
| Australia | Australian Taxation Office | 5 years from the date the tax return is lodged; different periods apply to some decline-in-value claims | https://www.ato.gov.au/individuals-and-families/income-deductions-offsets-and-records/records-you-need-to-keep (last updated 8 June 2026) |
| Germany | Abgabenordnung (AO), the federal fiscal code, read on the Federal Ministry of Justice portal | Ten years for books and records (Bücher und Aufzeichnungen); eight years for booking vouchers (Buchungsbelege); six years for the remaining documents. The period begins at the end of the calendar year in which the last entry was made or the document arose, and it does not end while the records matter for a tax whose assessment period is still open | https://www.gesetze-im-internet.de/ao_1977/__147.html (§ 147(3) and (4)) |
| Turkey | Vergi Usul Kanunu 213, the tax procedure code, read on the Presidency's legislation portal | Five years, beginning with the calendar year that follows the year the books and documents relate to. A taxpayer who is not required to keep books keeps invoices, expense slips and producer receipts for five years from the year after the date they were issued | https://www.mevzuat.gov.tr/MevzuatMetin/1.4.213.htm (Madde 253 and 254) |

Germany: the statute sorts documents into those three classes and does not name
a mileage log. The app places a mileage log in the first class, as a record
(Aufzeichnung); that placement is the app's reading of the statute's own
categories, not a sentence in it, and it is the longer of the periods.

## What the log itself must contain

| Country | Requirement | Source |
| --- | --- | --- |
| Australia | A logbook covering at least 12 continuous weeks, broadly representative of the travel, recording for every work-related journey the reason and purpose, the destination, the odometer reading at the start and at the end, and the total kilometres; plus odometer readings at the start and end of the logbook period. Each journey is entered at the end of the journey or as soon as possible after it. | https://www.ato.gov.au/individuals-and-families/income-deductions-offsets-and-records/deductions-you-can-claim/work-related-deductions/cars-transport-and-travel/motor-vehicle-and-car-expenses/expenses-for-a-car-you-own-or-lease/logbook-method (last updated 12 June 2026) |
| Canada | An accurate logbook of business travel kept for the whole year, showing for each business trip the date, the destination, the purpose and the number of kilometres driven. The odometer reading of each vehicle at the start and at the end of the fiscal period, and the dates and odometer readings when a vehicle is bought, sold or traded during the period. A full logbook for one complete year may set a base year, after which a three-month sample is accepted while use stays within 10% of the base year. Expenses are deductible only where they are reasonable and receipts support them. | https://www.canada.ca/en/revenue-agency/services/tax/businesses/topics/sole-proprietorships-partnerships/business-expenses/motor-vehicle-expenses/motor-vehicle-records.html (page dated 31 August 2026) |
| United States | Partly read. The IRS requires supporting documents for an expense to identify the payee, the amount paid, proof of payment, the date incurred and a description showing it was a business expense; a combination of documents may be needed to substantiate all the elements. Transportation expenses must be substantiated under Publication 463, whose element list (amount, time, place, business purpose) has not been read in this pass. | https://www.irs.gov/businesses/small-businesses-self-employed/what-kind-of-records-should-i-keep (page last reviewed 3 August 2026) |
| United Kingdom | HMRC requires records of all sales and income and of all business expenses, accurate, and identifying the business transactions; the guide does not prescribe a per-journey mileage log or its fields | https://www.gov.uk/self-employed-records/what-records-to-keep |
| Germany | Where a vehicle is used privately as well as for business, the private share may be assessed at the costs attributable to the private trips only where the total cost of the vehicle is shown by receipts and the ratio of private to other trips is shown by an ordnungsgemäßes Fahrtenbuch, a proper logbook. The statute states the requirement and does not list what the logbook must contain; this pass did not find that list on a page of the authority, so the app claims nothing about the logbook's form | https://www.gesetze-im-internet.de/estg/__6.html (§ 6(1) no. 4, sentence 3) |
| Turkey | Records kept under the code for dealings with third parties must be documented (Madde 227). Retention is set by Madde 253 and 254. The code does not prescribe a per-journey mileage log or the fields it would carry | https://www.mevzuat.gov.tr/MevzuatMetin/1.4.213.htm (Madde 227, 253, 254) |

Australia also settles the format question, which matters for the odometer
photo: the ATO accepts records in paper or electronic form, including photos of
written evidence, provided a copy is a true and clear copy of the original. The
photo the app stores is evidence of the odometer reading, not a substitute for
the reading itself, and it is kept beside the number.

## What this already means for the app

Two authorities ask for the same fields, and the trip form carries them:

- **Destination** and **reason for the journey**. Australia asks for both on
  every journey, and Canada asks for the destination and the purpose. The stop
  sheet has a destination field, a purpose, a category and, under "Add details",
  the reason for the journey. Nothing has to be written into the note field to
  satisfy either authority.
- **Journey entry at the end of the journey, or as soon as possible after it.**
  The app does this by design: the stop sheet opens the moment the trip ends.
- **Odometer at the start and the end of the period.** Canada asks for it for
  each vehicle. The report now prints both, taken from the first reading entered
  in the range and the last: "First reading in the range 41,260.0
  (2026-12-14) · Last reading in the range 41,505.8 (2026-12-18)". These are
  labelled as readings inside the range, with their dates, and are never
  called the period's opening and closing odometer.

Still open, and not fixed silently:

- **A base year and a three-month sample.** Canada allows a full logbook for one
  year to set a base year, after which a three-month sample is accepted while
  use stays within 10% of it. The app has no notion of a base year; every report
  is computed from the trips in its own range. This is a feature, not a wording
  change, and it is queued.
- **A 12-week logbook for Australia.** The ATO's logbook method wants at least
  12 continuous weeks that are broadly representative. The app records
  continuous weeks if the driver logs them, but it does not offer a logbook
  period with its own start and end and its own total.

## Rate rules already verified and shipped

| Country | What was verified | Source |
| --- | --- | --- |
| United States | 72.5 c/mile to 30 June 2026, 76 c/mile from 1 July 2026; medical and moving 20.5 then 23.5; charity 14 c | irs.gov standard-mileage-rates; Announcement 2026-11, 2026-29 I.R.B. 49 |
| United Kingdom | 55p first 10,000 business miles, 25p after, from 6 April 2026; 45p before; motorcycles 24p, bicycles 20p, passengers 5p; threshold per tax year across all vehicles | gov.uk travel-mileage-and-fuel-rates (updated 21 May 2026); Increasing mileage rates, 17 June 2026 |
| Canada | 2026: 73 c first 5,000 km, 67 c after; territories 77 and 71; 2025: 72 and 66 | canada.ca CRA automobile allowances; Finance Canada release 14 January 2026 |
| Australia | 91 c/km 2026-27; 88 c 2024-25 and 2025-26; maximum 5,000 km per car per income year; income year 1 July to 30 June | ato.gov.au cents-per-kilometre method (updated 12 August 2026); LI 2026/19, F2026L00785 |
| Germany | 0.38 euro per km from the first kilometre for the commute from 1 January 2026; business travel 0.30 euro; 4,500 euro ceiling only where no car is used | BMF Lohnsteuer-Handbuch 2026, Anhang 14; BMF tabellarische Übersicht 2026 |
| Turkey | No per-kilometre rate is published for business driving; 70% of a passenger car's running costs deductible; rent cap 46,000 lira a month; VAT and special consumption tax cap 1,200,000; depreciation bases 1,380,000 and 2,600,000 | Gelir Vergisi Genel Tebliği 332, Resmî Gazete 31.12.2025 sayı 33124 (5. mükerrer) |

## Method

1. Read the authority's page for the country, not a summary of it.
2. Record the document reference as the authority prints it, the date read, and
   the address.
3. If the page cannot be read, the row stays empty and the app ships nothing for
   it. An empty row is a finding, not a gap to fill with a guess.
4. A page that refuses a plain fetcher is opened in a browser before the row is
   called unread. A refusal to a fetcher is not the absence of a source.

## Odometer at the boundaries of a fiscal period (Canada)

Source, read 2026-12-18: Canada Revenue Agency, "Motor vehicle records",
page modified 2026-08-31,
https://www.canada.ca/en/revenue-agency/services/tax/businesses/topics/sole-proprietorships-partnerships/business-expenses/motor-vehicle-expenses/motor-vehicle-records.html

- "Record the odometer reading of each vehicle at the start and end of the
  fiscal period."
- "If you change motor vehicles during the fiscal period, record the dates of
  the changes and the odometer reading when you buy, sell, or trade the
  vehicle."
- A full logbook carries, for each business trip, the date, the destination,
  the purpose and the number of kilometres.

What the app does with it: a period reading is stored per vehicle with the
period's own two dates and two odometer values (`PeriodReading`). The report
prints them only when they were recorded, and a report over Canadian trips
that has none says "Odometer at the start and end of the period not recorded"
instead of printing the first and last reading inside the range as if they
were the boundaries. The readings are entered by hand on the reports screen;
they are never derived from trips.

Open, not done:
- A vehicle change inside the period (dates, and the odometer at buy, sell or
  trade) is not recorded yet.
- The base-year and three-month sample logbook, and the six-year retention of
  the full-year logbook, remain rules the app states but does not administer.
- The Canadian export is not called compliant until the boundary readings and
  the vehicle-change record exist.

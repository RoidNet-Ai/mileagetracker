# What each country's authority requires of a mileage log

Working file. The rule for this app is that no line of copy, no field on a
report and no feature is added unless the authority of that country says it.
Each row carries the document, the date it was read, and the address. Rows are
filled only from the authority's own page, never from an accountant's summary.

Read on 2026-12-18 unless a row says otherwise.

## Record retention and what the log must show

| Country | Authority | Retention | What the log must contain | Source |
| --- | --- | --- | --- | --- |
| United States | Internal Revenue Service | 3 years from filing, or 6 years where income is under-reported by more than 25%; indefinitely if no return or a fraudulent return | TODO: substantiation of car expenses from Publication 463 | https://www.irs.gov/businesses/small-businesses-self-employed/how-long-should-i-keep-records (page updated 30 June 2026) |
| United Kingdom | HM Revenue & Customs | At least 5 years after the 31 January submission deadline of the tax year; 15 months after filing for returns filed more than 4 years late | TODO: the mileage record HMRC accepts for the simplified rates | https://www.gov.uk/self-employed-records/how-long-to-keep-your-records |
| Canada | Canada Revenue Agency | TODO: 6 years is expected but the page has not been read yet | TODO | not yet read: the CRA "keeping records" page address used here returned not-found, a correct one must be found before this row is filled |
| Australia | Australian Taxation Office | TODO | TODO: the 12-week logbook rule and the odometer records it needs | not yet read |
| Germany | Bundesministerium der Finanzen | TODO: paragraph 147 of the Abgabenordnung, 6 years is expected | TODO: what a Fahrtenbuch must record, and when it is required | not yet read |
| Turkey | Gelir İdaresi Başkanlığı | TODO: Vergi Usul Kanunu 253, 5 years is expected | TODO: what a gider belgesi record needs for vehicle costs | not yet read |

## Rate rules already verified and shipped

These are in the app, with the same source discipline, and are listed here so
this file is the single place the country rules live.

| Country | What was verified | Source |
| --- | --- | --- |
| United States | 72.5 c/mile to 30 June 2026, 76 c/mile from 1 July 2026; medical and moving 20.5 then 23.5; charity 14 c | irs.gov standard-mileage-rates; Announcement 2026-11, 2026-29 I.R.B. 49 |
| United Kingdom | 55p first 10,000 business miles, 25p after, from 6 April 2026; 45p before; motorcycles 24p, bicycles 20p, passengers 5p; threshold per tax year across all vehicles | gov.uk travel-mileage-and-fuel-rates (updated 21 May 2026); Increasing mileage rates, 17 June 2026 |
| Canada | 2026: 73 c first 5,000 km, 67 c after; territories 77 and 71; 2025: 72 and 66 | canada.ca CRA automobile allowances; Finance Canada release 14 January 2026 |
| Australia | 91 c/km 2026-27; 88 c 2024-25 and 2025-26; maximum 5,000 km per car per income year; income year 1 July to 30 June | ato.gov.au cents-per-kilometre method (updated 12 August 2026); LI 2026/19, F2026L00785 |
| Germany | 0.38 euro per km from the first kilometre for the commute from 1 January 2026; business travel 0.30 euro; 4,500 euro ceiling only where no car is used | BMF Lohnsteuer-Handbuch 2026, Anhang 14; BMF tabellarische Uebersicht 2026 |
| Turkey | No per-kilometre rate is published for business driving; 70% of a passenger car's running costs deductible; rent cap 46,000 lira a month; VAT and special consumption tax cap 1,200,000; depreciation bases 1,380,000 and 2,600,000 | Gelir Vergisi Genel Tebliği 332, Resmî Gazete 31.12.2025 sayı 33124 (5. mükerrer) |

## Method

1. Read the authority's page for the country, not a summary of it.
2. Record the document reference as the authority prints it, the date read, and
   the address.
3. If the page cannot be read, the row stays empty and the app ships nothing
   for it. An empty row is a finding, not a gap to fill with a guess.

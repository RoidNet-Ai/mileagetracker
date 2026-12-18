# What each country's authority requires of a mileage log

The rule for this app: no line of copy, no field on a report and no feature is
added unless the authority of that country says it. Each row carries the
document, the date it was read, and the address. Rows are filled only from the
authority's own page, never from an accountant's summary.

Read on 2026-12-18.

## Record retention

| Country | Authority | How long | Source |
| --- | --- | --- | --- |
| United States | Internal Revenue Service | 3 years from filing; 6 years where income is under-reported by more than 25%; indefinitely if no return was filed or the return was fraudulent | https://www.irs.gov/businesses/small-businesses-self-employed/how-long-should-i-keep-records (page updated 30 June 2026) |
| United Kingdom | HM Revenue & Customs | At least 5 years after the 31 January submission deadline of the tax year; 15 months after filing where the return is more than 4 years late | https://www.gov.uk/self-employed-records/how-long-to-keep-your-records |
| Canada | Canada Revenue Agency | Six years from the end of the last tax year the records relate to; six years from filing if the return was late; longer where an objection or appeal is open | https://www.canada.ca/en/revenue-agency/services/tax/businesses/topics/keeping-records/where-keep-your-records-long-request-permission-destroy-them-early.html |
| Australia | Australian Taxation Office | 5 years from the date the tax return is lodged; different periods apply to some decline-in-value claims | https://www.ato.gov.au/individuals-and-families/income-deductions-offsets-and-records/records-you-need-to-keep (last updated 8 June 2026) |
| Germany | Bundesministerium der Finanzen | Not read yet: the Abgabenordnung page at gesetze-im-internet.de returns no text to a fetcher | not yet read |
| Turkey | Gelir İdaresi Başkanlığı | Not read yet: the consolidated law page returned nothing, and the PDF export stopped before article 253 | not yet read |

## What the log itself must contain

| Country | Requirement | Source |
| --- | --- | --- |
| Australia | A logbook covering at least 12 continuous weeks, broadly representative of the travel, recording for every work-related journey the reason and purpose, the destination, the odometer reading at the start and at the end, and the total kilometres; plus odometer readings at the start and end of the logbook period. Each journey is entered at the end of the journey or as soon as possible after it. | https://www.ato.gov.au/individuals-and-families/income-deductions-offsets-and-records/deductions-you-can-claim/work-related-deductions/cars-transport-and-travel/motor-vehicle-and-car-expenses/expenses-for-a-car-you-own-or-lease/logbook-method (last updated 12 June 2026) |
| United States | Partly read. The IRS requires supporting documents for an expense to identify the payee, the amount paid, proof of payment, the date incurred and a description showing it was a business expense; a combination of documents may be needed to substantiate all the elements. Transportation expenses must be substantiated under Publication 463, whose element list (amount, time, place, business purpose) has not been read in this pass. | https://www.irs.gov/businesses/small-businesses-self-employed/what-kind-of-records-should-i-keep (page last reviewed 3 August 2026) |
| United Kingdom | Not read yet: the record HMRC expects for simplified mileage has not been read in this pass | not yet read |
| Canada | Not read yet | not yet read |
| Germany | Not read yet: the Fahrtenbuch content rules have not been read in this pass | not yet read |
| Turkey | Not read yet | not yet read |

Australia also settles the format question, which matters for the odometer
photo: the ATO accepts records in paper or electronic form, including photos of
written evidence, provided a copy is a true and clear copy of the original. The
photo the app stores is evidence of the odometer reading, not a substitute for
the reading itself, and it is kept beside the number.

## What this already means for the app

Australia's requirement is checkable against the trip record as built, and it
names two fields the trip form does not show today:

- **Destination** and **reason for the journey**. The data model already carries
  a from and a to address, and a note, but the stop sheet asks for neither
  destination nor reason: it asks for a purpose, a category and a client. The
  category is a business label, not the journey's reason. A driver in Australia
  would have to put the destination in the note field to satisfy the ATO.
- **Journey entry at the end of the journey, or as soon as possible after it.**
  The app does this by design: the stop sheet opens the moment the trip ends.

This is a real, sourced gap and it is queued rather than fixed silently.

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

# Mileage Tracker: Trip Log

Unlimited manual trip logging, free forever. Every mileage rate in the app is
read from the tax authority that publishes it, with the effective dates and a
link, on a Sources screen inside the app.

Flutter, offline, no account. English, Arabic (RTL, Latin digits), Turkish and
German, each written as itself.

## What this build does

- One tap starts a trip, one tap ends it, and the odometer reading can be typed
  at either end or when the trip stops.
- Odometer photo per trip, kept in the app's own storage.
- Edit any trip, merge several into one, several vehicles, purpose categories
  and a client on every trip.
- CSV and PDF reports by date range and by client.
- Rate table for the United States, the United Kingdom, Canada, Australia,
  Germany and Turkey, with the tax year, the tiers, the mid-year changes and
  the money limits the law sets.

## The rate table is the point

`lib/rates/rate_data.dart` holds one entry per country and one period per rate
that applied for a range of dates. `lib/rates/sources.dart` holds the documents
those numbers were read from: publisher, title, document reference, address and
the date it was read. A test fails if any period or law note points at a source
that does not exist, and a second test fails if a country with no per-kilometre
rate ships a period anyway.

What the table deliberately gets right, and the reason it exists:

- **The United States changed its rate inside 2026.** 72.5 cents a mile to 30
  June, 76 cents from 1 July (IRS Announcement 2026-11). A trip is priced by its
  own date, so the two halves of the year do not collapse into one number.
- **The United Kingdom raised its rate for the first time since 2011.** 45p to
  55p for the first 10,000 miles, backdated to 6 April 2026, and the 10,000-mile
  threshold is counted per tax year across every vehicle.
- **Canada and Australia count a running total, not a per-trip allowance**, and
  Australia's cents-per-kilometre method stops at 5,000 km per car per year.
- **Germany has two different rates** (0.38 euro for the commute, 0.30 euro for
  business travel) and the commute rule changed on 1 January 2026.
- **Turkey publishes no per-kilometre rate at all.** The app says so, and shows
  the rules that do apply (70% of running costs, a 46,000 lira monthly rent cap,
  the depreciation limits) rather than inventing a number to fill a screen.

## Record keeping, per country, with the rule written down

The app tells a driver it follows their country's record-keeping rules, so each
of those rules is cited in the app and in this file, and each one is either
implemented or the app says plainly that it is not.

**Australia, ATO logbook method** (`ato_logbook_method`, page last updated
12 June 2026). The logbook must cover at least 12 continuous weeks and record,
for every work-related journey: the reason and purpose as well as the
destination, the odometer reading at the start and end, and the total
kilometres; and it must record the odometer at the start and end of the logbook
period and the kilometres travelled in it. What the app does with that:

- the trip sheet asks for the destination and the reason, and a work journey in
  Australia cannot be saved without them;
- the odometer at the start and the end of a journey is editable on the trip and
  is never discarded by a correction;
- the reports screen takes the logbook period's two odometer readings per
  vehicle, with their own dates, and prints them with the work-related distance
  and the business-use percentage;
- the CSV carries a `Destination`, a `Reason`, an `Odometer start` and an
  `Odometer end` column, plus a logbook block per vehicle that counts the
  journeys still missing a detail. A log with holes is reported as a log with
  holes, not as a compliant one.
- The cents per kilometre method pays for work-related kilometres only, so the
  Australian table carries a business rate and nothing else. A medical or moving
  trip in Australia returns "this country publishes no rate for this purpose"
  rather than a borrowed one.

**Canada, CRA motor vehicle records.** The record needs the odometer at the
start and end of the fiscal period for each vehicle, plus the dates and readings
of any mid-period change. The readings are entered by hand on the reports
screen, kept per vehicle and period, and printed by both the page and the CSV.
They are offered for a vehicle registered in Canada whether or not the selected
range holds a trip: an empty log is exactly when the readings still have to be
recorded.

**Germany** (`bmf_lsth_2026_overview` and `bmf_lsth_2026_anhang14`, both read
19 December 2026). Business travel by car is 0.30 euro a kilometre; the commute
is 0.38 euro from the first kilometre from 1 January 2026 (Anhang 14: "Ab
01.01.2026 beträgt die Entfernungspauschale zeitlich unbefristet 0,38 € ab dem
ersten Entfernungskilometer"), and 0.30 to 20 km plus 0.38 beyond for 2024-2026.
The app says on the rates screen that the commute rate is paid on the one-way
distance per working day, not on the kilometres driven there and back.

**Turkey** (`gib_332_gvk_teblig`, Resmî Gazete 31.12.2025 sayı 33124 5. mükerrer,
and the GİB infographic of the 2026 limits, read 19 December 2026). There is no
per-kilometre rate for a passenger car used in a trade or profession: expenses
are claimed from receipts with 70% of the running costs deductible (GVK 40/5 and
68/5), a monthly rent cap of 46,000 lira excluding VAT, 1,200,000 lira of VAT
and special consumption tax on a purchase, and depreciation bases of 1,380,000
and 2,600,000 lira. The app ships those limits and no invented rate.

## The unit a number was typed in

A reading is stored exactly as it was typed, with the unit it was typed in
(`Trip.unit` and `PeriodReading.unit`, `mi` or `km`), and is never overwritten by
a converted value: a log has to show what the odometer showed. Conversion
happens only in the arithmetic that prices a trip, which is why
`Trip.effectiveDistance` is the recorded number and `Trip.effectiveKm` is that
number in kilometres. A driver in the United States types 100 into a field
marked `mi`, sees 100 `mi` back on the trip, in the CSV and on the page, and the
trip is priced as 160.934 kilometres.

## One distance per journey

A journey that carries an odometer pair has its distance derived from that pair,
in `Trip`'s constructor, so a typed number beside a pair is never kept as a
second fact: the meter is the evidence. The trip sheet says so when the two
disagree ("the odometer readings give 30.0 km: the distance is taken from
them"), and every page, column and percentage then reads the same number. The
period's distance comes from the period's own two readings, never from the sum
of journeys, and a journey whose pair falls outside those readings is the case
the page flags.

## How long the record must be kept

Each country's retention rule is stated on its rates screen and printed on the
report, with the document it came from:

- **United States** 3 years after the return is filed (`irs_record_retention`).
- **United Kingdom** 5 years after the 31 January submission deadline of the tax
  year (`govuk_record_retention`).
- **Canada** 6 years from the end of the tax year, and the full 12-month logbook
  6 years from the end of the tax year in which it was last used to set the
  business use (`cra_motor_vehicle_records`).
- **Australia** 5 years after the end of the income year (`ato_logbook_method`).
- **Turkey** 5 years from the end of the calendar year that follows (`vuk_253`,
  Vergi Usul Kanunu md. 253).
- **Germany** no period is stated. Section 147 AO was not readable from an
  official source while this was written, and the app does not print a number
  it could not read.

Canada also sets how the business use is established: a full logbook for one
complete year is the base year, and a later year may use a three-month sample
while its business use stays within 10 % of the base year, with the year then
worked out from the sample and base-year percentages. The report labels a period
that covers twelve months or more as the base year and anything shorter as a
sample (`isBaseYearPeriod`). The 10 % comparison itself is not automated: the
page states the rule and prints both numbers it has, and the person decides
which year is the base year.

## Deliberate choices

- The log is one JSON document, written atomically with the previous version
  kept as `.bak`. A trip log is a record someone may need a year later, so a
  half-written file is not acceptable. No database plugin, no account.
- Automatic tracking is off until the person turns it on, and the location
  permission is asked for at that moment rather than at install. Detection is
  the phone's own activity recognition; only a drive that has started is
  recorded, by a foreground service with a visible notification. See
  `docs/auto-tracking-and-backup.md`.
- The log can be exported to a file the person owns and restored from it. The
  restore either puts everything back or refuses with a reason; nothing is
  silently repaired on the way in.
- No analytics, no crash reporting, no network calls except opening a source
  link in the browser.
- State is a `ChangeNotifier` handed down the tree rather than a state-management
  package: fewer moving parts in a build that must compile first time.

## Build

    flutter pub get
    flutter analyze
    flutter test
    flutter build apk --debug

Signed release builds use the keystore the repository owner uploads. Nothing in
this repository creates or replaces a signing key.

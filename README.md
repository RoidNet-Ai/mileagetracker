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

## Deliberate choices

- The log is one JSON document, written atomically with the previous version
  kept as `.bak`. A trip log is a record someone may need a year later, so a
  half-written file is not acceptable. No database plugin, no account.
- No location permission is requested in this version. Every trip is logged by
  hand; automatic background tracking comes after this foundation is right.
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

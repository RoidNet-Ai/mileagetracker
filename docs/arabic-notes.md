# Arabic notes - Mileage tracker

Read this before adding or changing an Arabic string in this app.

## What an audit found (20 December 2026)

Strings changed: 2 - both one defect: one word for two different things.

`العداد` was doing two jobs. `intro1Title` ("One tap starts the clock") said
لمسة تبدأ العداد and `tapToStart` said لمسة واحدة تشغّل العدّاد. أدخل قراءة العداد
الآن - the timer and the odometer in one word, in adjacent sentences. A reader is
told the tap starts the odometer, then asked for the odometer reading. The clock
is المؤقّت now; العداد means the odometer and nothing else.

Nothing else was changed. This app's Arabic is unusually good: the tax notes for
six countries (the US mid-year rise, the UK 10,000-mile threshold and 6 April
year, the Canadian base year and territories, the ATO cap and income year, the
German two rates and ceiling, Turkey's rent and VAT caps) all say what the
English says, with the numbers in the right place.

## Open item, and it is in the English, not the Arabic

`catRideshare` is "Rideshare or delivery" and `catDelivery` is "Delivery": two
categories where one contains the other's word, so the picker asks a driver to
choose between a set and its own subset. The Arabic mirrors the English
faithfully (توصيل أو نقل / توصيل), so it was left alone - changing it in Arabic
only would put the two languages out of step. Fix the English pair and the
Arabic should follow in the same commit.

## How the audit was done, and what it did not do

`lib/core/l10n/strings.dart` holds one map per language with identical keys, so
the pair was taken by key: 223 keys in each of en, ar, tr, de, all 223 read
against the English. Then the Arabic outside the table: `appNameAr` in
app_config.dart and the العربية label in settings_page.dart. There is no Arabic
in assets, so no content file went unread. Every user-facing line in this app
goes through the table - the class comment says so - which is why the coverage
here can be stated as complete rather than sampled.

A caution for the next reader, from this pass: a first extraction reported four
keys (`destinationRequired`, `reasonRequired`, `distanceFromOdometer`,
`logbookIncomplete`) as missing from the English table. They are not missing -
they are written across two lines, and the extractor read only single-line
entries. Adding them again broke the build with duplicate keys. Parse this file
as Dart, not line by line.

## How much was looked at

223 of 223 keys, and the only Arabic outside the table (2 strings). No sample,
no percentage: everything this app can show a reader was compared.

Gates, run here: Flutter 3.50.3, `flutter analyze` no issues, `flutter test` 79
of 79. No l10n generation in this repo (the table is hand-written), so there is
no generated mirror to drift.

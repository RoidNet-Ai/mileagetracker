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

## The two gig categories, settled

`catRideshare` was "Rideshare or delivery" and `catDelivery` was "Delivery": the
picker offered a set and its own subset, so a driver had two choices that both
said delivery. Checked before touching it: the nine categories in
`Category.defaults` are labels only. No rate, no deduction, no report logic
reads them - the only consumers are the picker and one CSV column - so they are
two real activities the app treats identically, not one thing wearing two names.

The first label was therefore wrong, not the second. It is "Rideshare" now, and
نقل الركاب in Arabic, with the stored id `rideshare` untouched so no saved trip
migrates. توصيل is delivery and nothing else.

Seen while checking, not changed: the CSV report writes `t.categoryId` - the raw
id, "sitevisit", "otherbusiness" - where a reader would expect the label the app
shows. It is not an Arabic defect and it is not this audit's to fix, but whoever
owns the export should decide.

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

## Third read, 21 December 2026 (a third reader, full table, gates run)

The table has grown since the pass above was written: it now holds 256 keys in
each of en, ar, tr and de, not 223. All 256 were read again, pair by key against
the English, plus the two Arabic strings outside the table (`appNameAr` and the
العربية label in the language picker). There is no Arabic in assets, checked
again here.

Strings changed: 9 Arabic. One defect, in nine places.

"The period" was السنة المالية - fiscal year - on the reports screen, while the
user picks any start and end date they like on that same screen, and while two
other strings on it already said الفترة. A driver reading بداية السنة المالية
believes the app is showing a tax year, and files the wrong range. It is الفترة
throughout now:

- `fiscalPeriodReadings`, `fiscalPeriodIntro`, `periodStartReading`,
  `periodEndReading`, `periodDistance`, `periodStartDate`, `periodEndDate`,
  `periodReadingMissing`.

The evidence that the Arabic was the odd one out and not the English: the Turkish
and German tables both say "period" (Dönem, Periode) in every one of those keys.
The السنة المالية that remains in the file is correct - it is the Australian
income year in `retainAuFrom`, `noteAuCap`, `noteAuIncomeYear` and
`periodAuRaised`.

The ninth is a name: `odometerEnd` said العداد في النهاية while `odometerStart`
said قراءة العداد عند البدء - the same pair of fields, one naming the reading and
one naming the meter. It reads قراءة العداد عند الانتهاء now.

## How much was looked at (third read)

258 pairs: 256 of 256 keys in the table, plus the 2 Arabic strings outside it.
No sample. Everything this app can show a reader was compared against its
English source.

Not read: nothing in this app is outside the table. The tax notes for the six
countries were read again line by line and still say what the English says.

Gates, run here on Flutter 3.50.3: `flutter analyze --no-fatal-infos` reports no
issues; `flutter test` 98 of 98 pass. No golden moved - the period card is
covered by the layout tests, not by a stored frame. No l10n generation in this
repo, so there is no generated mirror to drift.

## A class half-fixed looks done

Read the strings as a class, not one at a time. Three classes have bitten this
audit four separate times: a count with its noun dropped ("{n}" where the English
says "{n} questions"), one label for two different actions, and one thing named
two ways in the same app. When you fix one member of a class, find every other
member in the same file before you close the app - the next reader will not
re-open it, and a half-fixed class reads exactly like a finished one. In this
fleet the count strings are the ones most often left half-fixed: check every
string whose English contains a number.

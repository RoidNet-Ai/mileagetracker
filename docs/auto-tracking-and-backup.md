# Automatic tracking and backup

Two things make a mileage log survive a real year: a drive that is recorded
without a tap, and a record that outlives the phone.

## Automatic tracking

Off until the person turns it on. The permission is asked for at the moment of
the switch, never at install, and the battery cost is written on the switch
itself rather than in a help page.

**Detection is the phone's, not the app's.** Android's activity recognition
service already watches for a change of activity on the device. The app asks it
for two transitions only, into a vehicle and out of one. Between drives there
is no location request at all, so the cost is a detection cost and not a
tracking cost: nothing is spent on a day the person does not drive.

The alternatives and why they lost:

- **A continuous low-power location request** would hold a fix all day to
  notice something that happens for twenty minutes. That is the battery cost
  the competitors are criticised for.
- **A significant-motion sensor plus an accelerometer classifier** needs no
  dependency, but it cannot tell a car from a bus or a train, and a
  misclassified drive is a wrong row in a tax log.

**Recording is a foreground service with a visible notification.** A trip that
stops recording when the app is closed is worse than no automatic tracking,
because the person would trust it. The notification is the price of the record
and also the way to stop it.

While a drive is being recorded the service asks for balanced-accuracy
locations every 20 seconds and every 25 metres, and refuses a fix that would
imply a speed no car reaches: a bad fix is a bad fix, not invented kilometres.

**What arrives in the log.** The recorded drive becomes an ordinary trip,
marked `autoRecorded`, with the distance the phone measured in kilometres. It
is not added when:

- the driver is in the middle of a tapped trip,
- a trip already covers those hours (within ten minutes at either end),
- the drive is under 200 metres or under two minutes, which is a car park or a
  GPS wobble rather than a journey.

The intake rules are in `lib/tracking/auto_tracking.dart` and each one is held
by a test in `test/tracking_test.dart`.

## Backup

A file the person owns. No account, no server, no sign-in: an account is a
thing that can be lost too, which is the whole reason this exists.

The file is JSON with an envelope (`format`, `formatVersion`, `schemaVersion`,
`exportedAt`) around the log itself, plus the odometer photos as bytes.

The restore either puts all of it back or refuses and changes nothing:

- a file that is not a backup, a format from a newer app, or a damaged record
  is refused with the reason printed on the screen;
- a field this version does not know stops the restore, because dropping it
  would be the same class of defect as a stored value being quietly repaired;
- a value the app would otherwise repair - an unknown purpose that
  `Purpose.fromId` would file as business, a country code that `countryByCode`
  would replace with another country - is refused instead;
- a trip that points at a vehicle or a category the file does not carry is
  refused;
- a photo that was already missing on the phone the backup came from is named
  in the file and named again after the restore, never dropped in silence.

The log as it stands is copied to `mileage_log.before-restore.json` before it
is replaced, so a restore of the wrong file is undoable on the phone itself.

The proof is `test/backup_test.dart`: export, wipe the log, import, and the
report's rows and totals are compared to the ones printed before the wipe.

## What the stores must be told

Location is collected, in the background, only while the person has turned
automatic tracking on, is used only to measure the drive, is stored only on the
phone, is never shared with anyone, and can be turned off at any time by the
switch that turned it on.

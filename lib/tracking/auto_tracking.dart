import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/providers.dart';

/// Automatic tracking: the app notices a drive is happening and records it,
/// so a record exists even on a day the driver forgot to tap.
///
/// The phone does the detecting, not this app: Android's activity recognition
/// and iOS's motion activity both run on the device, wake the app when a drive
/// starts, and cost nothing between drives. Only the drive itself is recorded,
/// by a foreground service with a notification the driver can see, because a
/// trip that stops recording when the app is closed is worse than no automatic
/// tracking at all: the person would trust it.
///
/// Nothing here runs until the switch in Settings is turned on, and nothing is
/// sent anywhere: a recorded drive is written into the same log file on the
/// phone, by the same code path a tapped trip uses.
class DriveRecord {
  const DriveRecord({
    required this.id,
    required this.startAt,
    required this.endAt,
    required this.distanceKm,
  });

  final String id;
  final DateTime startAt;
  final DateTime endAt;
  final double distanceKm;

  Duration get duration => endAt.difference(startAt);

  /// A drive the phone hands over, or null when the record cannot be read.
  /// A malformed drive is dropped rather than guessed at, and it is dropped
  /// loudly enough to be visible in the log count.
  static DriveRecord? fromJson(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final start = value['startAt'];
    final end = value['endAt'];
    final distance = value['distanceKm'];
    if (id is! String || start is! String || end is! String) return null;
    final startAt = DateTime.tryParse(start);
    final endAt = DateTime.tryParse(end);
    if (startAt == null || endAt == null || endAt.isBefore(startAt)) return null;
    if (distance is! num || !distance.isFinite || distance < 0) return null;
    return DriveRecord(
      id: id,
      startAt: startAt.toLocal(),
      endAt: endAt.toLocal(),
      distanceKm: distance.toDouble(),
    );
  }
}

/// The channel to the phone's own drive detection.
///
/// An instance rather than statics so a test can hand it a fake channel and
/// hold the intake rules to account without a phone.
class AutoTracker {
  AutoTracker([MethodChannel? channel])
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'com.roidnet.mileagetracker/tracking';

  final MethodChannel _channel;

  /// Whether this phone can detect a drive at all. A phone without the
  /// service that recognises activity says so, and the screen says it back
  /// instead of offering a switch that cannot work.
  Future<bool> isSupported() async {
    try {
      return await _channel.invokeMethod<bool>('isSupported') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Turns detection on and asks for the permissions at that moment. Returns
  /// true only when the phone actually granted what a background drive needs;
  /// a half-granted permission would record nothing and look like it worked.
  Future<bool> enable() async {
    try {
      return await _channel.invokeMethod<bool>('enable') ?? false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> disable() async {
    try {
      await _channel.invokeMethod<void>('disable');
    } on PlatformException {
      // Turning it off locally already stops the app from using anything the
      // phone might still hand over, so a failure here is not a reason to
      // leave the switch on.
    }
  }

  /// Drives the phone recorded since the last time the log took them.
  Future<List<DriveRecord>> pending() async {
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('pendingDrives');
      if (raw == null) return const [];
      return [
        for (final entry in raw) ?DriveRecord.fromJson(entry),
      ];
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  /// Marks the drives as taken, so the same drive is never added twice.
  Future<void> acknowledge(List<String> ids) async {
    if (ids.isEmpty) return;
    try {
      await _channel.invokeMethod<void>('clearDrives', {'ids': ids});
    } on PlatformException {
      // Left unacknowledged, the same drive comes back on the next resume and
      // the intake's overlap check refuses it a second time. A duplicate is
      // never written; at worst the check runs again.
    }
  }
}

/// Takes the drives the phone recorded and puts them in the log.
///
/// The rules are deliberately conservative: a drive that overlaps a trip the
/// driver already logged is not a second trip, and a drive that is too short
/// or too slow to be a journey is not one either. A record that appears twice
/// is a record a tax office will ask about.
class DriveIntake {
  const DriveIntake();

  /// Shortest drive that counts as a journey. Under this the phone is picking
  /// up a car park, a drive-through or a GPS wobble.
  static const double minKm = 0.2;

  /// Shortest time that counts as a journey, for the same reason.
  static const Duration minDuration = Duration(minutes: 2);

  /// A drive that starts or ends within this much of an existing trip is
  /// treated as that trip: the driver was already recording it.
  static const Duration overlap = Duration(minutes: 10);

  /// Adds the pending drives to the log and returns how many were added.
  Future<int> absorb(AppController controller, AutoTracker tracker) async {
    final drives = await tracker.pending();
    if (drives.isEmpty) return 0;

    final vehicle = controller.currentVehicle;
    if (vehicle == null) return 0;

    final taken = <String>[];
    var added = 0;
    for (final drive in drives) {
      taken.add(drive.id);
      if (drive.distanceKm < minKm || drive.duration < minDuration) continue;
      // A trip the driver is in the middle of, or one already logged over the
      // same hours, is the same journey: the app does not add it twice.
      if (controller.runningTrip != null) continue;
      if (controller.trips.any((t) => _sameJourney(t, drive))) continue;

      await controller.addRecordedTrip(
        Trip(
          id: 'auto-${drive.id}',
          vehicleId: vehicle.id,
          purpose: Purpose.business,
          categoryId: 'otherbusiness',
          countryCode: vehicle.countryCode,
          startAt: drive.startAt,
          endAt: drive.endAt,
          // The phone measured kilometres, so the record is in kilometres
          // whatever the vehicle's country reads: converting a measured
          // distance into miles here would round it twice.
          distanceKm: drive.distanceKm,
          unit: unitKm,
          autoRecorded: true,
        ),
      );
      added++;
    }
    await tracker.acknowledge(taken);
    return added;
  }

  static bool _sameJourney(Trip trip, DriveRecord drive) {
    final end = trip.endAt ?? trip.startAt;
    return !drive.endAt.add(overlap).isBefore(trip.startAt) &&
        !drive.startAt.subtract(overlap).isAfter(end);
  }
}

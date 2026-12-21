import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/providers.dart';

/// A drive record handed over by the Android service.
class DriveRecord {
  const DriveRecord({
    required this.id,
    required this.startAt,
    required this.endAt,
    required this.distanceKm,
    this.rejectedFixCount = 0,
    this.error,
  });

  final String id;
  final DateTime startAt;
  final DateTime endAt;
  final double distanceKm;
  final int rejectedFixCount;
  final String? error;

  Duration get duration => endAt.difference(startAt);

  Map<String, Object?> toJson() => {
        'id': id,
        'startAt': startAt.toUtc().toIso8601String(),
        'endAt': endAt.toUtc().toIso8601String(),
        'distanceKm': distanceKm,
        'rejectedFixCount': rejectedFixCount,
        'error': error,
      };

  /// A drive the phone hands over, or null when the record cannot be read.
  /// A malformed drive is dropped rather than guessed at.
  static DriveRecord? fromJson(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final start = value['startAt'];
    final end = value['endAt'];
    final distance = value['distanceKm'];
    final rejected = value['rejectedFixCount'] ?? 0;
    final error = value['error'];
    if (id is! String || start is! String || end is! String) return null;
    if (rejected is! int || rejected < 0) return null;
    if (error != null && error is! String) return null;
    final startAt = DateTime.tryParse(start);
    final endAt = DateTime.tryParse(end);
    if (startAt == null || endAt == null || endAt.isBefore(startAt)) return null;
    if (distance is! num || !distance.isFinite || distance < 0) return null;
    return DriveRecord(
      id: id,
      startAt: startAt.toLocal(),
      endAt: endAt.toLocal(),
      distanceKm: distance.toDouble(),
      rejectedFixCount: rejected,
      error: error is String ? error : null,
    );
  }
}

class TrackingStatus {
  const TrackingStatus({this.rejectedFixCount = 0, this.error});

  final int rejectedFixCount;
  final String? error;

  static TrackingStatus fromJson(Object? value) {
    if (value is! Map) return const TrackingStatus();
    final rejected = value['rejectedFixCount'];
    final error = value['error'];
    return TrackingStatus(
      rejectedFixCount: rejected is int && rejected >= 0 ? rejected : 0,
      error: error is String && error.isNotEmpty ? error : null,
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

  /// Whether this phone can recognise a drive at all.
  Future<bool> isSupported() async {
    try {
      return await _channel.invokeMethod<bool>('isSupported') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> isEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('isTrackingEnabled') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Turns detection on. True means permissions are present and the native
  /// transition subscription was confirmed by Play services.
  Future<bool> enable() async {
    try {
      return await _channel.invokeMethod<bool>('enable') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> disable() async {
    try {
      await _channel.invokeMethod<void>('disable');
    } on PlatformException {
      // The setting remains off locally even if native unregistering fails.
    } on MissingPluginException {
      // iOS detection is not implemented yet.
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

  Future<void> acknowledge(List<String> ids) async {
    if (ids.isEmpty) return;
    try {
      await _channel.invokeMethod<void>('clearDrives', {'ids': ids});
    } on PlatformException {
      // Left unacknowledged; the overlap check prevents duplicate log entries.
    } on MissingPluginException {
      // iOS detection is not implemented yet.
    }
  }

  Future<TrackingStatus> status() async {
    try {
      return TrackingStatus.fromJson(
        await _channel.invokeMethod<Object?>('trackingStatus'),
      );
    } on PlatformException {
      return const TrackingStatus();
    } on MissingPluginException {
      return const TrackingStatus();
    }
  }

  Future<void> clearStatus() async {
    try {
      await _channel.invokeMethod<void>('clearTrackingStatus');
    } on PlatformException {
      // The status remains available for the next settings visit.
    } on MissingPluginException {
      // iOS detection is not implemented yet.
    }
  }
}

/// Takes the drives the phone recorded and puts valid, non-overlapping trips in
/// the log. Invalid measurements are not turned into plausible-looking miles.
class DriveIntake {
  const DriveIntake();

  static const double minKm = 0.2;
  static const Duration minDuration = Duration(minutes: 2);
  static const Duration overlap = Duration(minutes: 10);

  Future<int> absorb(AppController controller, AutoTracker tracker) async {
    final drives = await tracker.pending();
    if (drives.isEmpty) return 0;

    final vehicle = controller.currentVehicle;
    if (vehicle == null) return 0;

    final accepted = tripsFromPending(
      drives: drives,
      existingTrips: controller.trips,
      vehicle: vehicle,
    );
    for (final trip in accepted) {
      await controller.addRecordedTrip(trip);
    }
    await tracker.acknowledge(drives.map((drive) => drive.id).toList());
    return accepted.length;
  }

  /// Pure conversion shared by intake and backup export. It only includes
  /// complete measurements that pass the log's thresholds and overlap rules.
  static List<Trip> tripsFromPending({
    required Iterable<DriveRecord> drives,
    required Iterable<Trip> existingTrips,
    required Vehicle vehicle,
  }) {
    final existing = existingTrips.toList();
    if (existing.any((trip) => trip.running)) return const [];
    final added = <Trip>[];
    for (final drive in drives) {
      if (drive.error != null ||
          drive.distanceKm < minKm ||
          drive.duration < minDuration) {
        continue;
      }
      if (existing.any((trip) => _sameJourney(trip, drive)) ||
          added.any((trip) => _sameJourney(trip, drive))) {
        continue;
      }
      added.add(
        Trip(
          id: 'auto-${drive.id}',
          vehicleId: vehicle.id,
          purpose: Purpose.business,
          categoryId: 'otherbusiness',
          countryCode: vehicle.countryCode,
          startAt: drive.startAt,
          endAt: drive.endAt,
          distanceKm: drive.distanceKm,
          unit: unitKm,
          autoRecorded: true,
          rejectedFixCount: drive.rejectedFixCount,
        ),
      );
    }
    return added;
  }

  static bool _sameJourney(Trip trip, DriveRecord drive) {
    final end = trip.endAt ?? trip.startAt;
    return !drive.endAt.add(overlap).isBefore(trip.startAt) &&
        !drive.startAt.subtract(overlap).isAfter(end);
  }
}

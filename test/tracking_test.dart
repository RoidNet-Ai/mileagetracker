import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:mileagetracker/tracking/auto_tracking.dart';

/// The intake rules are where an automatic log goes wrong quietly: a drive
/// added twice, or a car-park shuffle logged as a journey, is a figure a tax
/// office will ask about. Each rule is held here.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(AutoTracker.channelName);
  late Directory dir;
  late AppController controller;
  late List<Object?> handed;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('tracking');
    final store = await AppStore.open(dir);
    await store.replace(AppData(
      trips: [
        Trip(
          id: 't1',
          vehicleId: 'v1',
          purpose: Purpose.business,
          categoryId: 'otherbusiness',
          countryCode: 'US',
          startAt: DateTime(2026, 12, 20, 8, 0),
          endAt: DateTime(2026, 12, 20, 8, 30),
          distanceKm: 20,
        ),
      ],
      vehicles: const [Vehicle(id: 'v1', name: 'Van', countryCode: 'US')],
      categories: Category.defaults,
      settings: const AppSettings(language: 'en', defaultVehicleId: 'v1'),
    ));
    controller = AppController(store);
    handed = [];
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  void answerWith(List<Map<String, Object?>> drives) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'pendingDrives':
          return drives;
        case 'clearDrives':
          handed.addAll(
            (call.arguments as Map)['ids'] as List,
          );
          return null;
        case 'isSupported':
          return true;
        default:
          return null;
      }
    });
  }

  Map<String, Object?> drive({
    required String id,
    required DateTime start,
    required DateTime end,
    required double km,
  }) =>
      {
        'id': id,
        'startAt': start.toIso8601String(),
        'endAt': end.toIso8601String(),
        'distanceKm': km,
      };

  test('a drive that is not already in the log is added and marked', () async {
    answerWith([
      drive(
        id: 'd1',
        start: DateTime(2026, 12, 20, 17, 0),
        end: DateTime(2026, 12, 20, 17, 25),
        km: 14.6,
      ),
    ]);
    final added = await const DriveIntake().absorb(controller, AutoTracker(channel));

    expect(added, 1);
    expect(controller.trips.length, 2);
    final trip = controller.trips.last;
    expect(trip.autoRecorded, isTrue);
    expect(trip.effectiveDistance, closeTo(14.6, 1e-9));
    expect(trip.unit, unitKm);
    expect(trip.vehicleId, 'v1');
    expect(handed, ['d1']);
  });

  test('a drive over a trip the driver already logged is not added twice', () async {
    answerWith([
      drive(
        id: 'd2',
        start: DateTime(2026, 12, 20, 8, 5),
        end: DateTime(2026, 12, 20, 8, 32),
        km: 19.8,
      ),
    ]);
    final added = await const DriveIntake().absorb(controller, AutoTracker(channel));

    expect(added, 0);
    expect(controller.trips.length, 1);
    // Taken off the phone's list all the same: it will never become a trip.
    expect(handed, ['d2']);
  });

  test('a shuffle in a car park is not a journey', () async {
    answerWith([
      drive(
        id: 'd3',
        start: DateTime(2026, 12, 20, 12, 0),
        end: DateTime(2026, 12, 20, 12, 1),
        km: 0.05,
      ),
      drive(
        id: 'd4',
        start: DateTime(2026, 12, 20, 13, 0),
        end: DateTime(2026, 12, 20, 13, 1),
        km: 3.0,
      ),
    ]);
    final added = await const DriveIntake().absorb(controller, AutoTracker(channel));

    expect(added, 0);
    expect(controller.trips.length, 1);
    expect(handed, ['d3', 'd4']);
  });

  test('nothing is added while a tapped trip is still running', () async {
    await controller.startTrip(unit: unitKm);
    answerWith([
      drive(
        id: 'd5',
        start: DateTime(2026, 12, 20, 19, 0),
        end: DateTime(2026, 12, 20, 19, 30),
        km: 12,
      ),
    ]);
    final added = await const DriveIntake().absorb(controller, AutoTracker(channel));

    expect(added, 0);
    expect(controller.trips.length, 2);
  });

  test('a phone that cannot detect a drive says so instead of failing', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => null);
    expect(await AutoTracker(channel).isSupported(), isFalse);
    expect(await AutoTracker(channel).pending(), isEmpty);
  });
}

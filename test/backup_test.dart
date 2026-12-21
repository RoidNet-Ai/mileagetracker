import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mileagetracker/data/backup.dart';
import 'package:mileagetracker/data/models.dart';
import 'package:mileagetracker/data/providers.dart';
import 'package:mileagetracker/data/store.dart';
import 'package:mileagetracker/report/export.dart';
import 'package:mileagetracker/tracking/auto_tracking.dart';

/// The backup is the thing that makes a lost phone survivable, so it is tested
/// the way it is used: export the log, wipe the phone, import the file, and
/// check that the report prints the same figures it printed before.
void main() {
  late Directory dir;
  late AppController controller;
  late String photoBytes;

  AppData sample() => AppData(
        trips: [
          Trip(
            id: 't1',
            vehicleId: 'v1',
            purpose: Purpose.business,
            categoryId: 'delivery',
            countryCode: 'US',
            startAt: DateTime(2026, 7, 2, 8, 15),
            endAt: DateTime(2026, 7, 2, 9, 5),
            startOdometer: 12040,
            endOdometer: 12071.5,
            unit: unitMiles,
            client: 'DoorDash',
            note: 'Downtown run',
            photoPath: '${dir.path}/odometer/t1.jpg',
            fromAddress: 'Depot',
            toAddress: '5th and Main',
          ),
          Trip(
            id: 't2',
            vehicleId: 'v2',
            purpose: Purpose.business,
            categoryId: 'sitevisit',
            countryCode: 'AU',
            startAt: DateTime(2026, 8, 3, 7, 30),
            endAt: DateTime(2026, 8, 3, 8, 20),
            startOdometer: 41000,
            endOdometer: 41042,
            unit: unitKm,
            toAddress: 'Customer depot',
            note: 'Delivered the order',
          ),
          Trip(
            id: 't3',
            vehicleId: 'v2',
            purpose: Purpose.personal,
            categoryId: 'mine',
            countryCode: 'TR',
            startAt: DateTime(2026, 12, 1, 18, 0),
            endAt: DateTime(2026, 12, 1, 18, 40),
            distanceKm: 18.4,
            unit: unitKm,
            note: 'Market',
          ),
        ],
        vehicles: const [
          Vehicle(
            id: 'v1',
            name: 'Transit Van',
            plate: '34 ABC 123',
            make: 'Ford',
            countryCode: 'US',
            unitMiles: true,
            openingOdometer: 11800,
          ),
          Vehicle(id: 'v2', name: 'Corolla', countryCode: 'AU'),
        ],
        categories: const [
          ...Category.defaults,
          Category(id: 'mine', nameKey: null, customName: 'My own trips'),
        ],
        periodReadings: [
          PeriodReading(
            id: 'p1',
            vehicleId: 'v1',
            start: DateTime(2026, 1, 1),
            startOdometer: 11000,
            end: DateTime(2026, 12, 31),
            endOdometer: 12100,
            unit: unitMiles,
          ),
        ],
        settings: const AppSettings(
          language: 'ar',
          defaultCountry: 'US',
          unitMode: 'mi',
          defaultVehicleId: 'v1',
          autoTrackEnabled: true,
        ),
      );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('backup');
    final store = await AppStore.open(Directory('${dir.path}/log'));
    await store.replace(sample());
    controller = AppController(store);
    // A real photo on disk, so the backup has to carry bytes and not a path.
    final folder = Directory('${dir.path}/odometer');
    await folder.create(recursive: true);
    photoBytes = base64Encode(List<int>.generate(64, (i) => i * 3));
    await File('${folder.path}/t1.jpg').writeAsBytes(base64Decode(photoBytes));
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  List<List<String>> reportRows(AppController c) => ReportBuilder(c).csvRows(
        trips: c.trips,
        from: DateTime(2026, 1, 1),
        to: DateTime(2026, 12, 31),
      );

  test('export, wipe, import: the log and its report come back identical', () async {
    final before = reportRows(controller);
    final beforeTotals = controller.totalsByCurrency(controller.trips);
    final beforeTrips = [for (final t in controller.trips) t.toJson()];

    final text = await Backup.encode(controller.store);

    // The wipe: a new phone, or the same phone with nothing on it.
    await controller.restoreLog(AppData.empty());
    expect(controller.trips, isEmpty);
    expect(reportRows(controller).length, lessThan(before.length));

    final report = await Backup.restore(controller, text);

    expect(report.trips, 3);
    expect(report.vehicles, 2);
    expect(report.photos, 1);
    expect(report.missingPhotos, isEmpty);
    expect(report.autoTrackingRequested, isTrue);

    // The same report, row for row and figure for figure.
    expect(reportRows(controller), before);
    expect(controller.totalsByCurrency(controller.trips), beforeTotals);

    // The photo is a file again, with the same bytes, and the trip points at
    // the file on this phone rather than the path of the old one.
    final photoPath = controller.trips.firstWhere((t) => t.id == 't1').photoPath;
    expect(photoPath, isNotNull);
    expect(await File(photoPath!).readAsBytes(), base64Decode(photoBytes));

    // Every other field of every record survived the trip through the file.
    final afterTrips = [
      for (final t in controller.trips) t.toJson()..['photoPath'] = null,
    ];
    final expected = [
      for (final t in beforeTrips) Map<String, dynamic>.from(t)..['photoPath'] = null,
    ];
    expect(afterTrips, expected);
    expect(controller.vehicles.map((v) => v.toJson()).toList(),
        sample().vehicles.map((v) => v.toJson()).toList());
    expect(controller.periodReadings.map((r) => r.toJson()).toList(),
        sample().periodReadings.map((r) => r.toJson()).toList());
    expect(controller.settings.toJson(),
        sample().settings.copyWith(autoTrackEnabled: false).toJson());
    expect(controller.categories.map((c) => c.id).toList(),
        sample().categories.map((c) => c.id).toList());
  });

  test('pending native drives are included as trips in the backup file', () async {
    final text = await Backup.encode(
      controller.store,
      pendingDrives: [
        DriveRecord(
          id: 'pending-1',
          startAt: DateTime(2026, 12, 2, 8),
          endAt: DateTime(2026, 12, 2, 8, 30),
          distanceKm: 12.4,
          rejectedFixCount: 2,
        ),
      ],
    );
    final backup = Backup.decode(text);
    final trip = backup.data.trips.singleWhere((t) => t.id == 'auto-pending-1');
    expect(trip.autoRecorded, isTrue);
    expect(trip.effectiveKm, closeTo(12.4, 1e-9));
    expect(trip.rejectedFixCount, 2);
  });

  test('a restore leaves the log as it was when the file is refused', () async {
    final text = await Backup.encode(controller.store);
    final broken = (jsonDecode(text) as Map<String, dynamic>);
    (broken['data'] as Map<String, dynamic>)['trips'] = [
      {
        ...((broken['data'] as Map<String, dynamic>)['trips'] as List).first
            as Map<String, dynamic>,
        'countryCode': 'ZZ',
      },
    ];

    await expectLater(
      Backup.restore(controller, jsonEncode(broken)),
      throwsA(isA<BackupRefusal>()),
    );
    expect(controller.trips.length, 3);
    expect(File('${controller.store.dir.path}/mileage_log.before-restore.json')
        .existsSync(), isFalse);
  });

  test('a file that is not a backup is refused, not guessed at', () {
    expect(() => Backup.decode('hello'), throwsA(isA<BackupRefusal>()));
    expect(
      () => Backup.decode(jsonEncode({'format': 'something.else'})),
      throwsA(isA<BackupRefusal>()),
    );
  });

  test('a field this version does not know stops the restore', () async {
    final text = await Backup.encode(controller.store);
    final broken = jsonDecode(text) as Map<String, dynamic>;
    final trips = (broken['data'] as Map<String, dynamic>)['trips'] as List;
    (trips.first as Map<String, dynamic>)['fuelLitres'] = 12.5;

    await expectLater(
      () => Backup.decode(jsonEncode(broken)),
      throwsA(isA<BackupRefusal>().having(
        (e) => e.key,
        'key',
        'backupUnknownField',
      )),
    );
  });

  test('a value the app would otherwise repair is refused instead', () async {
    // Purpose.fromId answers "business" for anything unknown, and
    // countryByCode answers the first country it has: both would file this
    // trip under a claim that is not the person's.
    Future<void> refused(void Function(Map<String, dynamic> trip) damage) async {
      final text = await Backup.encode(controller.store);
      final root = jsonDecode(text) as Map<String, dynamic>;
      final trips = (root['data'] as Map<String, dynamic>)['trips'] as List;
      damage(trips.first as Map<String, dynamic>);
      await expectLater(
        () => Backup.decode(jsonEncode(root)),
        throwsA(isA<BackupRefusal>()),
      );
    }

    await refused((t) => t['purpose'] = 'holiday');
    await refused((t) => t['countryCode'] = 'ZZ');
    await refused((t) => t['unit'] = 'miles');
    await refused((t) => t['vehicleId'] = 'v9');
    await refused((t) => t['categoryId'] = 'nope');
    await refused((t) => t['startAt'] = 'yesterday');
  });

  test('a schema 2 backup still restores with no rejected-fix metadata', () async {
    final root = jsonDecode(await Backup.encode(controller.store)) as Map<String, dynamic>;
    root['schemaVersion'] = 2;
    final data = root['data'] as Map<String, dynamic>;
    data['schemaVersion'] = 2;
    for (final trip in data['trips'] as List) {
      (trip as Map<String, dynamic>).remove('rejectedFixCount');
    }
    final backup = Backup.decode(jsonEncode(root));
    expect(backup.data.trips.every((trip) => trip.rejectedFixCount == 0), isTrue);
  });

  test('a backup from a newer app is refused with the reason', () async {
    final text = await Backup.encode(controller.store);
    final root = jsonDecode(text) as Map<String, dynamic>;
    root['formatVersion'] = Backup.formatVersion + 1;
    expect(
      () => Backup.decode(jsonEncode(root)),
      throwsA(isA<BackupRefusal>().having((e) => e.key, 'key', 'backupNewer')),
    );
  });

  test('a photo that is already gone is named, not dropped in silence', () async {
    await File('${dir.path}/odometer/t1.jpg').delete();
    final text = await Backup.encode(controller.store);
    final backup = Backup.decode(text);
    expect(backup.missingPhotos, ['t1']);

    await controller.restoreLog(AppData.empty());
    final report = await Backup.restore(controller, text);
    expect(report.missingPhotos, ['t1']);
    expect(report.photos, 0);
    expect(controller.trips.firstWhere((t) => t.id == 't1').photoPath, '');
  });

  test('the log as it stood is copied before a restore replaces it', () async {
    final text = await Backup.encode(controller.store);
    await controller.restoreLog(AppData.empty());
    await Backup.restore(controller, text);
    final snapshot =
        File('${controller.store.dir.path}/mileage_log.before-restore.json');
    expect(snapshot.existsSync(), isTrue);
    final saved = AppData.fromJson(
      jsonDecode(await snapshot.readAsString()) as Map<String, dynamic>,
    );
    expect(saved.trips, isEmpty);
  });
}

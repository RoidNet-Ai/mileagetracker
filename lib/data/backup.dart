import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../rates/rate_data.dart';
import 'models.dart';
import 'providers.dart';
import 'store.dart';
import '../tracking/auto_tracking.dart';

/// A backup is a file the person owns: no account, no server, no sign-in.
///
/// An account is a thing that can be lost too, which is the whole reason this
/// exists. The file holds everything the log needs to be rebuilt exactly -
/// trips, vehicles, purposes, odometer readings, notes, categories, the
/// settings that decide how the figures are read, and the odometer photos -
/// and the restore either puts all of it back or refuses and changes nothing.
///
/// The refusal matters as much as the restore. A log that comes back with a
/// field quietly dropped, a country code silently replaced by another one, or
/// a distance that was recomputed on the way in is worse than a log that was
/// not restored at all, because the person has no way to see it happened.

/// Why a restore did not happen. [key] is a string key the screen translates;
/// [detail] is the field or record that could not be accepted, printed as it
/// stands so the file can be found and fixed.
class BackupRefusal implements Exception {
  const BackupRefusal(this.key, {this.detail});

  final String key;
  final String? detail;

  @override
  String toString() => 'BackupRefusal($key${detail == null ? '' : ': $detail'})';
}

/// What a restore put back.
class RestoreReport {
  const RestoreReport({
    required this.trips,
    required this.vehicles,
    required this.categories,
    required this.periodReadings,
    required this.photos,
    required this.missingPhotos,
    required this.autoTrackingRequested,
  });

  final int trips;
  final int vehicles;
  final int categories;
  final int periodReadings;
  final int photos;

  /// Photos the backup named but could not carry, because the file was
  /// already gone from the phone it was made on. Named, never silent.
  final List<String> missingPhotos;
  final bool autoTrackingRequested;
}

class Backup {
  const Backup({
    required this.data,
    required this.photos,
    required this.missingPhotos,
    required this.exportedAt,
  });

  final AppData data;

  /// Trip id to the photo's bytes, base64, exactly as they were on the phone
  /// the backup was made on.
  final Map<String, String> photos;
  final List<String> missingPhotos;
  final DateTime exportedAt;

  static const String formatTag = 'com.roidnet.mileagetracker.backup';

  /// The version of the file's own envelope. A file with a higher number is
  /// from a later app, and this build refuses it rather than guessing which
  /// of its fields it may ignore.
  static const int formatVersion = 1;

  /// The version of the log inside the envelope. It travels with the file so
  /// a backup cannot be read as a log of a different shape.
  static const int logSchemaVersion = 3;

  // ---------------------------------------------------------------- writing

  /// The whole log as the text of one file.
  ///
  /// The photos are read from the phone here, so a photo that is already
  /// missing is named in [missingPhotos] instead of disappearing without a
  /// word.
  static Future<String> encode(
    AppStore store, {
    Iterable<DriveRecord> pendingDrives = const [],
    DateTime? now,
  }) async {
    final current = store.data;
    Vehicle? vehicle;
    final defaultVehicleId = current.settings.defaultVehicleId;
    if (defaultVehicleId != null) {
      for (final candidate in current.vehicles) {
        if (candidate.id == defaultVehicleId) {
          vehicle = candidate;
          break;
        }
      }
    }
    vehicle ??= current.vehicles.isEmpty ? null : current.vehicles.first;
    final pendingTrips = vehicle == null
        ? const <Trip>[]
        : DriveIntake.tripsFromPending(
            drives: pendingDrives,
            existingTrips: current.trips,
            vehicle: vehicle,
          );
    final data = AppData(
      trips: [...current.trips, ...pendingTrips],
      vehicles: current.vehicles,
      categories: current.categories,
      periodReadings: current.periodReadings,
      settings: current.settings,
    );
    final photos = <String, String>{};
    final missing = <String>[];
    for (final trip in data.trips) {
      final path = trip.photoPath;
      if (path == null || path.isEmpty) continue;
      final file = File(path);
      if (!await file.exists()) {
        missing.add(trip.id);
        continue;
      }
      photos[trip.id] = base64Encode(await file.readAsBytes());
    }

    return const JsonEncoder.withIndent('  ').convert({
      'format': formatTag,
      'formatVersion': formatVersion,
      'schemaVersion': logSchemaVersion,
      'exportedAt': (now ?? DateTime.now()).toIso8601String(),
      'data': data.toJson(),
      'photos': photos,
      'missingPhotos': missing,
    });
  }

  /// Writes the backup beside the reports, under a name that says what it is
  /// and when it was made, and returns the file so it can be shared.
  static Future<File> writeFile(
    AppStore store, {
    Iterable<DriveRecord> pendingDrives = const [],
    DateTime? now,
  }) async {
    final text = await encode(store, pendingDrives: pendingDrives, now: now);
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory(p.join(dir.path, 'backups'));
    await folder.create(recursive: true);
    final stamp = (now ?? DateTime.now());
    String two(int v) => v.toString().padLeft(2, '0');
    final name = 'mileagetracker-backup-${stamp.year}${two(stamp.month)}'
        '${two(stamp.day)}-${two(stamp.hour)}${two(stamp.minute)}.json';
    final file = File(p.join(folder.path, name));
    await file.writeAsString(text, flush: true);
    return file;
  }

  // ---------------------------------------------------------------- reading

  /// Reads a backup file and holds it to every rule the log itself obeys.
  ///
  /// Throws [BackupRefusal] rather than repairing anything: a value this
  /// build cannot read is reported, not replaced by a default.
  static Backup decode(String text) {
    Object? raw;
    try {
      raw = jsonDecode(text);
    } on FormatException {
      throw const BackupRefusal('backupNotJson');
    }
    final root = _object(raw, 'file');
    _knownKeys(root, const {
      'format',
      'formatVersion',
      'schemaVersion',
      'exportedAt',
      'data',
      'photos',
      'missingPhotos',
    }, 'file');

    if (root['format'] != formatTag) {
      throw const BackupRefusal('backupWrongFormat');
    }
    final version = _int(root['formatVersion'], 'formatVersion');
    if (version > formatVersion) {
      throw BackupRefusal('backupNewer', detail: '$version');
    }
    if (version < 1) throw BackupRefusal('backupDamaged', detail: 'formatVersion');
    final schema = _int(root['schemaVersion'], 'schemaVersion');
    if (schema > logSchemaVersion) {
      throw BackupRefusal('backupNewer', detail: '$schema');
    }
    if (schema < 2) throw BackupRefusal('backupDamaged', detail: 'schemaVersion');

    final exportedAt = _date(root['exportedAt'], 'exportedAt');
    final dataObject = _object(root['data'], 'data');
    if (_int(dataObject['schemaVersion'], 'data.schemaVersion') != schema) {
      throw const BackupRefusal('backupDamaged', detail: 'schemaVersion');
    }
    final data = _data(dataObject);

    final photos = <String, String>{};
    final photoMap = _object(root['photos'] ?? const <String, dynamic>{}, 'photos');
    for (final entry in photoMap.entries) {
      final bytes = entry.value;
      if (bytes is! String) {
        throw BackupRefusal('backupDamaged', detail: 'photos.${entry.key}');
      }
      // The photo has to be bytes this app can write back. A string that is
      // not base64 is a damaged file, not a photo to skip.
      try {
        base64Decode(bytes);
      } on FormatException {
        throw BackupRefusal('backupDamaged', detail: 'photos.${entry.key}');
      }
      photos[entry.key] = bytes;
    }

    final missing = <String>[];
    final missingRaw = root['missingPhotos'] ?? const <dynamic>[];
    if (missingRaw is! List) {
      throw BackupRefusal('backupDamaged', detail: 'missingPhotos');
    }
    for (final id in missingRaw) {
      if (id is! String) {
        throw BackupRefusal('backupDamaged', detail: 'missingPhotos');
      }
      missing.add(id);
    }

    // A trip that names a photo the file does not carry and does not name as
    // missing would come back without its photo and with nothing said.
    for (final trip in data.trips) {
      final path = trip.photoPath;
      if (path == null || path.isEmpty) continue;
      if (!photos.containsKey(trip.id) && !missing.contains(trip.id)) {
        throw BackupRefusal('backupPhotoMissing', detail: trip.id);
      }
    }
    for (final id in photos.keys) {
      if (!data.trips.any((t) => t.id == id)) {
        throw BackupRefusal('backupDamaged', detail: 'photos.$id');
      }
    }

    return Backup(
      data: data,
      photos: photos,
      missingPhotos: missing,
      exportedAt: exportedAt,
    );
  }

  // ---------------------------------------------------------------- restore

  /// Replaces the log on this phone with the one in [text].
  ///
  /// The log as it stands is copied to `mileage_log.before-restore.json`
  /// first, so a restore of the wrong file is undoable on the phone itself.
  static Future<RestoreReport> restore(AppController controller, String text) async {
    final backup = decode(text);
    final store = controller.store;

    await store.snapshot('mileage_log.before-restore.json');
    final autoTrackingRequested = backup.data.settings.autoTrackEnabled;

    // A backup records the user's choice, not this phone's OS permission or
    // Play services registration. Keep the switch off until this phone grants
    // permissions and confirms a new transition subscription.
    final restoredSettings = backup.data.settings.copyWith(autoTrackEnabled: false);

    // The photos go in before the log does. If writing one fails, the log on
    // the phone is still the one it was, and the leftover files are unused
    // pictures rather than trips pointing at nothing.
    final photoDir = store.photosDir;
    await photoDir.create(recursive: true);
    final restoredPaths = <String, String>{};
    for (final entry in backup.photos.entries) {
      final file = File(p.join(photoDir.path, '${entry.key}.jpg'));
      await file.writeAsBytes(base64Decode(entry.value), flush: true);
      restoredPaths[entry.key] = file.path;
    }

    final trips = [
      for (final trip in backup.data.trips)
        if (trip.photoPath == null || trip.photoPath!.isEmpty)
          trip
        else if (restoredPaths.containsKey(trip.id))
          trip.copyWith(photoPath: restoredPaths[trip.id])
        else
          // The file was already gone on the phone the backup came from. The
          // trip is restored as it was recorded, without a photo, and the
          // screen says how many that happened to.
          trip.copyWith(photoPath: ''),
    ];

    await controller.restoreLog(AppData(
      trips: trips,
      vehicles: backup.data.vehicles,
      categories: backup.data.categories,
      periodReadings: backup.data.periodReadings,
      settings: restoredSettings,
    ));

    return RestoreReport(
      trips: trips.length,
      vehicles: backup.data.vehicles.length,
      categories: backup.data.categories.length,
      periodReadings: backup.data.periodReadings.length,
      photos: restoredPaths.length,
      missingPhotos: backup.missingPhotos,
      autoTrackingRequested: autoTrackingRequested,
    );
  }

  // ------------------------------------------------------------- validation

  static AppData _data(Map<String, dynamic> j) {
    _knownKeys(j, const {
      'schemaVersion',
      'trips',
      'periodReadings',
      'vehicles',
      'categories',
      'settings',
    }, 'data');
    final schema = _int(j['schemaVersion'], 'schemaVersion');
    if (schema > logSchemaVersion) {
      throw BackupRefusal('backupNewer', detail: '$schema');
    }
    if (schema < 2) throw BackupRefusal('backupDamaged', detail: 'schemaVersion');

    final vehicles = [
      for (final (i, v) in _list(j['vehicles'], 'vehicles').indexed)
        _vehicle(_object(v, 'vehicles[$i]'), 'vehicles[$i]'),
    ];
    _unique(vehicles.map((v) => v.id), 'vehicles');

    final categories = [
      for (final (i, c) in _list(j['categories'], 'categories').indexed)
        _category(_object(c, 'categories[$i]'), 'categories[$i]'),
    ];
    _unique(categories.map((c) => c.id), 'categories');

    final periodReadings = [
      for (final (i, r) in _list(j['periodReadings'], 'periodReadings').indexed)
        _periodReading(_object(r, 'periodReadings[$i]'), 'periodReadings[$i]'),
    ];
    _unique(periodReadings.map((r) => r.id), 'periodReadings');

    final trips = [
      for (final (i, t) in _list(j['trips'], 'trips').indexed)
        _trip(_object(t, 'trips[$i]'), 'trips[$i]'),
    ];
    _unique(trips.map((t) => t.id), 'trips');

    final settings = _settings(
      _object(j['settings'] ?? const <String, dynamic>{}, 'settings'),
    );

    // A record that points at something the file does not carry would come
    // back as a trip priced by the wrong country's table or filed under a
    // category the reports cannot name.
    for (final trip in trips) {
      if (!vehicles.any((v) => v.id == trip.vehicleId)) {
        throw BackupRefusal('backupMissingVehicle', detail: trip.id);
      }
      if (!categories.any((c) => c.id == trip.categoryId)) {
        throw BackupRefusal('backupMissingCategory', detail: trip.id);
      }
    }
    for (final reading in periodReadings) {
      if (!vehicles.any((v) => v.id == reading.vehicleId)) {
        throw BackupRefusal('backupMissingVehicle', detail: reading.id);
      }
    }
    final defaultVehicle = settings.defaultVehicleId;
    if (defaultVehicle != null && !vehicles.any((v) => v.id == defaultVehicle)) {
      throw BackupRefusal('backupMissingVehicle', detail: defaultVehicle);
    }

    return AppData(
      trips: trips,
      vehicles: vehicles,
      categories: categories,
      periodReadings: periodReadings,
      settings: settings,
    );
  }

  static Trip _trip(Map<String, dynamic> j, String where) {
    _knownKeys(j, const {
      'id',
      'vehicleId',
      'purpose',
      'categoryId',
      'countryCode',
      'startAt',
      'endAt',
      'startOdometer',
      'endOdometer',
      'distance',
      'unit',
      'client',
      'note',
      'photoPath',
      'fromAddress',
      'toAddress',
      'running',
      'autoRecorded',
      'rejectedFixCount',
    }, where);
    final id = _string(j['id'], '$where.id');
    final purpose = _string(j['purpose'], '$where.purpose');
    if (!Purpose.values.any((p) => p.name == purpose)) {
      // PurposeId.fromId quietly answers "business" for anything it does not
      // know, which would file a personal drive under a claimable purpose.
      throw BackupRefusal('backupDamaged', detail: '$where.purpose');
    }
    final unit = _string(j['unit'], '$where.unit');
    if (unit != unitKm && unit != unitMiles) {
      throw BackupRefusal('backupDamaged', detail: '$where.unit');
    }
    _country(_string(j['countryCode'], '$where.countryCode'), '$where.countryCode');

    final startAt = _date(j['startAt'], '$where.startAt');
    final endRaw = j['endAt'];
    final endAt = endRaw == null ? null : _date(endRaw, '$where.endAt');
    if (endAt != null && endAt.isBefore(startAt)) {
      throw BackupRefusal('backupDamaged', detail: '$where.endAt');
    }

    final startOdometer = _optionalNumber(j['startOdometer'], '$where.startOdometer');
    final endOdometer = _optionalNumber(j['endOdometer'], '$where.endOdometer');
    if (startOdometer != null &&
        endOdometer != null &&
        endOdometer < startOdometer) {
      throw BackupRefusal('backupDamaged', detail: '$where.endOdometer');
    }

    final photoPath = j['photoPath'] == null
        ? null
        : _string(j['photoPath'], '$where.photoPath');

    return Trip(
      id: id,
      vehicleId: _string(j['vehicleId'], '$where.vehicleId'),
      purpose: PurposeId.fromId(purpose),
      categoryId: _string(j['categoryId'], '$where.categoryId'),
      countryCode: _string(j['countryCode'], '$where.countryCode'),
      startAt: startAt,
      endAt: endAt,
      startOdometer: startOdometer,
      endOdometer: endOdometer,
      distance: _number(j['distance'], '$where.distance'),
      unit: unit,
      client: _string(j['client'], '$where.client'),
      note: _string(j['note'], '$where.note'),
      photoPath: photoPath,
      fromAddress: _string(j['fromAddress'], '$where.fromAddress'),
      toAddress: _string(j['toAddress'], '$where.toAddress'),
      running: _bool(j['running'], '$where.running'),
      autoRecorded: _bool(j['autoRecorded'], '$where.autoRecorded'),
      rejectedFixCount: j['rejectedFixCount'] == null
          ? 0
          : _int(j['rejectedFixCount'], '$where.rejectedFixCount'),
    );
  }

  static Vehicle _vehicle(Map<String, dynamic> j, String where) {
    _knownKeys(j, const {
      'id',
      'name',
      'plate',
      'make',
      'countryCode',
      'unitMiles',
      'openingOdometer',
    }, where);
    final code = _string(j['countryCode'], '$where.countryCode');
    _country(code, '$where.countryCode');
    final name = _string(j['name'], '$where.name');
    if (name.trim().isEmpty) {
      throw BackupRefusal('backupDamaged', detail: '$where.name');
    }
    return Vehicle(
      id: _string(j['id'], '$where.id'),
      name: name,
      plate: _string(j['plate'], '$where.plate'),
      make: _string(j['make'], '$where.make'),
      countryCode: code,
      unitMiles: _bool(j['unitMiles'], '$where.unitMiles'),
      openingOdometer: _number(j['openingOdometer'], '$where.openingOdometer'),
    );
  }

  static Category _category(Map<String, dynamic> j, String where) {
    _knownKeys(j, const {'id', 'nameKey', 'customName'}, where);
    final custom = j['customName'] == null
        ? null
        : _string(j['customName'], '$where.customName');
    final nameKey = j['nameKey'] == null
        ? null
        : _string(j['nameKey'], '$where.nameKey');
    if (nameKey == null && (custom == null || custom.trim().isEmpty)) {
      throw BackupRefusal('backupDamaged', detail: where);
    }
    return Category(
      id: _string(j['id'], '$where.id'),
      nameKey: nameKey,
      customName: custom,
    );
  }

  static PeriodReading _periodReading(Map<String, dynamic> j, String where) {
    _knownKeys(j, const {
      'id',
      'vehicleId',
      'start',
      'startOdometer',
      'end',
      'endOdometer',
      'unit',
    }, where);
    final unit = _string(j['unit'], '$where.unit');
    if (unit != unitKm && unit != unitMiles) {
      throw BackupRefusal('backupDamaged', detail: '$where.unit');
    }
    final start = _date(j['start'], '$where.start');
    final end = _date(j['end'], '$where.end');
    final startOdometer = _number(j['startOdometer'], '$where.startOdometer');
    final endOdometer = _number(j['endOdometer'], '$where.endOdometer');
    if (end.isBefore(start) || endOdometer < startOdometer) {
      throw BackupRefusal('backupDamaged', detail: where);
    }
    return PeriodReading(
      id: _string(j['id'], '$where.id'),
      vehicleId: _string(j['vehicleId'], '$where.vehicleId'),
      start: start,
      startOdometer: startOdometer,
      end: end,
      endOdometer: endOdometer,
      unit: unit,
    );
  }

  static AppSettings _settings(Map<String, dynamic> j) {
    _knownKeys(j, const {
      'language',
      'defaultCountry',
      'unitMode',
      'defaultVehicleId',
      'autoTrackEnabled',
    }, 'settings');
    final language = _string(j['language'], 'settings.language');
    if (language != 'system' &&
        !const ['en', 'ar', 'tr', 'de'].contains(language)) {
      throw BackupRefusal('backupDamaged', detail: 'settings.language');
    }
    final country = _string(j['defaultCountry'], 'settings.defaultCountry');
    _country(country, 'settings.defaultCountry');
    final unitMode = _string(j['unitMode'], 'settings.unitMode');
    if (!const ['auto', 'km', 'mi'].contains(unitMode)) {
      throw BackupRefusal('backupDamaged', detail: 'settings.unitMode');
    }
    return AppSettings(
      language: language,
      defaultCountry: country,
      unitMode: unitMode,
      defaultVehicleId: j['defaultVehicleId'] == null
          ? null
          : _string(j['defaultVehicleId'], 'settings.defaultVehicleId'),
      autoTrackEnabled: _bool(j['autoTrackEnabled'], 'settings.autoTrackEnabled'),
    );
  }

  // ------------------------------------------------------------ primitives

  static void _country(String code, String where) {
    // countryByCode falls back to the first country it has for anything it
    // does not know, which would price a log from an unknown country at the
    // wrong rates without saying so.
    if (!allCountries.any((c) => c.code == code)) {
      throw BackupRefusal('backupDamaged', detail: where);
    }
  }

  static Map<String, dynamic> _object(Object? value, String where) {
    if (value is! Map<String, dynamic>) {
      throw BackupRefusal('backupDamaged', detail: where);
    }
    return value;
  }

  static List<dynamic> _list(Object? value, String where) {
    if (value is! List) {
      throw BackupRefusal('backupDamaged', detail: where);
    }
    return value;
  }

  /// Every key in the file has to be a key this build knows. A field that is
  /// silently dropped on the way in is the defect this whole class exists to
  /// prevent, so an unknown one stops the restore instead.
  static void _knownKeys(
    Map<String, dynamic> j,
    Set<String> known,
    String where,
  ) {
    for (final key in j.keys) {
      if (!known.contains(key)) {
        throw BackupRefusal('backupUnknownField', detail: '$where.$key');
      }
    }
  }

  static void _unique(Iterable<String> ids, String where) {
    final seen = <String>{};
    for (final id in ids) {
      if (!seen.add(id)) {
        throw BackupRefusal('backupDamaged', detail: '$where.$id');
      }
    }
  }

  static String _string(Object? value, String where) {
    if (value is! String) {
      throw BackupRefusal('backupDamaged', detail: where);
    }
    return value;
  }

  static bool _bool(Object? value, String where) {
    if (value is! bool) {
      throw BackupRefusal('backupDamaged', detail: where);
    }
    return value;
  }

  static int _int(Object? value, String where) {
    if (value is! int) {
      throw BackupRefusal('backupDamaged', detail: where);
    }
    return value;
  }

  static double _number(Object? value, String where) {
    if (value is! num || !value.isFinite || value < 0) {
      throw BackupRefusal('backupDamaged', detail: where);
    }
    return value.toDouble();
  }

  static double? _optionalNumber(Object? value, String where) =>
      value == null ? null : _number(value, where);

  static DateTime _date(Object? value, String where) {
    final text = _string(value, where);
    final parsed = DateTime.tryParse(text);
    if (parsed == null) {
      throw BackupRefusal('backupDamaged', detail: where);
    }
    return parsed.toLocal();
  }
}

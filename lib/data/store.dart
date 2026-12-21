import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'models.dart';

class AppSettings {
  const AppSettings({
    this.language = 'system',
    this.defaultCountry = 'US',
    this.unitMode = 'auto',
    this.defaultVehicleId,
    this.autoTrackEnabled = false,
  });

  /// 'system', 'en', 'ar', 'tr' or 'de'.
  final String language;
  final String defaultCountry;

  /// 'auto' follows the country's own unit (miles in the US and the UK),
  /// 'km' and 'mi' override it.
  final String unitMode;
  final String? defaultVehicleId;

  /// Whether the app records drives by itself. Off until the person turns it
  /// on: the permission is asked for at the moment of the switch, never at
  /// install, and nothing is recorded before that.
  ///
  /// It lives in the log's settings rather than in the phone's own storage so
  /// that a restored backup brings the choice with it, and so that turning it
  /// off on one screen turns it off everywhere.
  final bool autoTrackEnabled;

  AppSettings copyWith({
    String? language,
    String? defaultCountry,
    String? unitMode,
    String? defaultVehicleId,
    bool? autoTrackEnabled,
  }) =>
      AppSettings(
        language: language ?? this.language,
        defaultCountry: defaultCountry ?? this.defaultCountry,
        unitMode: unitMode ?? this.unitMode,
        defaultVehicleId: defaultVehicleId ?? this.defaultVehicleId,
        autoTrackEnabled: autoTrackEnabled ?? this.autoTrackEnabled,
      );

  Map<String, dynamic> toJson() => {
        'language': language,
        'defaultCountry': defaultCountry,
        'unitMode': unitMode,
        'defaultVehicleId': defaultVehicleId,
        'autoTrackEnabled': autoTrackEnabled,
      };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
        language: (j['language'] as String?) ?? 'system',
        defaultCountry: (j['defaultCountry'] as String?) ?? 'US',
        unitMode: (j['unitMode'] as String?) ?? 'auto',
        defaultVehicleId: j['defaultVehicleId'] as String?,
        autoTrackEnabled: (j['autoTrackEnabled'] as bool?) ?? false,
      );
}

class AppData {
  AppData({
    required this.trips,
    required this.vehicles,
    required this.categories,
    required this.settings,
    this.periodReadings = const [],
  });

  final List<Trip> trips;
  final List<Vehicle> vehicles;
  final List<Category> categories;
  final AppSettings settings;

  /// Odometer readings at the boundaries of a fiscal period, per vehicle.
  /// Kept beside the trips because they are evidence the trips cannot carry.
  final List<PeriodReading> periodReadings;

  static AppData empty() => AppData(
        trips: [],
        vehicles: const [],
        categories: Category.defaults,
        settings: const AppSettings(),
      );

  Map<String, dynamic> toJson() => {
        'schemaVersion': 3,
        'trips': trips.map((t) => t.toJson()).toList(),
        'periodReadings': periodReadings.map((r) => r.toJson()).toList(),
        'vehicles': vehicles.map((v) => v.toJson()).toList(),
        'categories': categories.map((c) => c.toJson()).toList(),
        'settings': settings.toJson(),
      };

  factory AppData.fromJson(Map<String, dynamic> j) => AppData(
        trips: ((j['trips'] as List?) ?? const [])
            .map((e) => Trip.fromJson(e as Map<String, dynamic>))
            .toList(),
        vehicles: ((j['vehicles'] as List?) ?? const [])
            .map((e) => Vehicle.fromJson(e as Map<String, dynamic>))
            .toList(),
        categories: ((j['categories'] as List?) ?? const [])
            .map((e) => Category.fromJson(e as Map<String, dynamic>))
            .toList(),
        settings: AppSettings.fromJson(
          (j['settings'] as Map<String, dynamic>?) ?? const {},
        ),
        // A log written before this record existed simply has none, which is
        // the truth: nobody has recorded a boundary reading yet.
        periodReadings: ((j['periodReadings'] as List?) ?? const [])
            .map((e) => PeriodReading.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// The whole log is one JSON document on the phone, written atomically: a new
/// file is written beside the old one and renamed over it, and the previous
/// version is kept as a `.bak`. A trip log is the record someone may need to
/// show a tax office a year later, so a half-written file is not acceptable.
class AppStore {
  AppStore._(this.dir, this.data);

  final Directory dir;
  AppData data;

  File get file => File(p.join(dir.path, 'mileage_log.json'));
  File get backup => File(p.join(dir.path, 'mileage_log.bak.json'));

  /// Where the odometer photos live. Inside the log's own folder, so a photo
  /// and the trip that names it travel together and a backup can find both.
  Directory get photosDir => Directory(p.join(dir.path, 'odometer'));

  /// A copy of the log as it stands, under its own name, before something
  /// replaces it. A restore that turns out to be the wrong file has to be
  /// undoable on the phone itself, not only on a computer.
  Future<File> snapshot(String name) async {
    final target = File(p.join(dir.path, name));
    await target.writeAsString(jsonEncode(data.toJson()), flush: true);
    return target;
  }

  static Future<AppStore> open(Directory dir) async {
    await dir.create(recursive: true);
    final store = AppStore._(dir, AppData.empty());
    final f = store.file;
    if (await f.exists()) {
      try {
        store.data = AppData.fromJson(
          jsonDecode(await f.readAsString()) as Map<String, dynamic>,
        );
      } catch (_) {
        // A damaged main file falls back to the previous good copy rather
        // than to an empty log, because an empty log looks like data loss.
        final b = store.backup;
        if (await b.exists()) {
          store.data = AppData.fromJson(
            jsonDecode(await b.readAsString()) as Map<String, dynamic>,
          );
        }
      }
    }
    return store;
  }

  Future<void> save() async {
    final text = jsonEncode(data.toJson());
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(text, flush: true);
    if (await file.exists()) {
      await file.copy(backup.path);
    }
    await tmp.rename(file.path);
  }

  Future<void> replace(AppData next) async {
    data = next;
    await save();
  }
}

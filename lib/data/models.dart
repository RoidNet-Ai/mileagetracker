/// The purpose a trip is logged under. Only [business], [medical], [moving],
/// [charity] and [commute] have a published rate in any of the countries this
/// build ships; [personal] is never claimable and is kept so the log is a
/// complete record of the vehicle's use, which is what a tax office asks for.
enum Purpose { business, personal, medical, moving, charity, commute }

extension PurposeId on Purpose {
  String get id => name;

  static Purpose fromId(String id) =>
      Purpose.values.firstWhere((p) => p.name == id, orElse: () => Purpose.business);

  /// Whether a rate table may produce an amount for this purpose.
  bool get claimable => this != Purpose.personal;
}

class Category {
  const Category({required this.id, required this.nameKey, this.customName});

  final String id;

  /// A translation key for the built-in categories, or null for a custom one.
  final String? nameKey;
  final String? customName;

  Map<String, dynamic> toJson() => {
        'id': id,
        'nameKey': nameKey,
        'customName': customName,
      };

  factory Category.fromJson(Map<String, dynamic> j) => Category(
        id: j['id'] as String,
        nameKey: j['nameKey'] as String?,
        customName: j['customName'] as String?,
      );

  static const List<Category> defaults = [
    Category(id: 'rideshare', nameKey: 'catRideshare'),
    Category(id: 'delivery', nameKey: 'catDelivery'),
    Category(id: 'sales', nameKey: 'catSales'),
    Category(id: 'trades', nameKey: 'catTrades'),
    Category(id: 'sitevisit', nameKey: 'catSiteVisit'),
    Category(id: 'training', nameKey: 'catTraining'),
    Category(id: 'otherbusiness', nameKey: 'catOtherBusiness'),
    Category(id: 'commute', nameKey: 'catCommute'),
    Category(id: 'personal', nameKey: 'catPersonal'),
  ];
}

class Vehicle {
  const Vehicle({
    required this.id,
    required this.name,
    this.plate = '',
    this.make = '',
    required this.countryCode,
    this.unitMiles = false,
    this.openingOdometer = 0,
  });

  final String id;
  final String name;
  final String plate;
  final String make;

  /// The country whose rate table applies to this vehicle by default.
  final String countryCode;
  final bool unitMiles;
  final double openingOdometer;

  Vehicle copyWith({
    String? name,
    String? plate,
    String? make,
    String? countryCode,
    bool? unitMiles,
    double? openingOdometer,
  }) =>
      Vehicle(
        id: id,
        name: name ?? this.name,
        plate: plate ?? this.plate,
        make: make ?? this.make,
        countryCode: countryCode ?? this.countryCode,
        unitMiles: unitMiles ?? this.unitMiles,
        openingOdometer: openingOdometer ?? this.openingOdometer,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'plate': plate,
        'make': make,
        'countryCode': countryCode,
        'unitMiles': unitMiles,
        'openingOdometer': openingOdometer,
      };

  factory Vehicle.fromJson(Map<String, dynamic> j) => Vehicle(
        id: j['id'] as String,
        name: j['name'] as String,
        plate: (j['plate'] as String?) ?? '',
        make: (j['make'] as String?) ?? '',
        countryCode: (j['countryCode'] as String?) ?? 'US',
        unitMiles: (j['unitMiles'] as bool?) ?? false,
        openingOdometer: ((j['openingOdometer'] as num?) ?? 0).toDouble(),
      );
}

/// The odometer at the two boundaries of a fiscal period, kept as its own
/// record.
///
/// The Canada Revenue Agency asks for "the odometer reading of each vehicle at
/// the start and end of the fiscal period". A date filter cannot produce that
/// reading: the first trip logged inside a range is not the reading at the
/// range's start, and calling it one would put a false number in front of a
/// tax office. So the person records the two readings with the period's own
/// dates, and the app keeps them.
class PeriodReading {
  const PeriodReading({
    required this.id,
    required this.vehicleId,
    required this.start,
    required this.startOdometer,
    required this.end,
    required this.endOdometer,
  });

  final String id;
  final String vehicleId;
  final DateTime start;
  final double startOdometer;
  final DateTime end;
  final double endOdometer;

  /// What the meter moved over the period. The tax share is claimed distance
  /// divided by this, so the two figures have to come from the same source.
  double get distance => endOdometer - startOdometer;

  Map<String, dynamic> toJson() => {
        'id': id,
        'vehicleId': vehicleId,
        'start': start.toIso8601String(),
        'startOdometer': startOdometer,
        'end': end.toIso8601String(),
        'endOdometer': endOdometer,
      };

  factory PeriodReading.fromJson(Map<String, dynamic> j) => PeriodReading(
        id: j['id'] as String,
        vehicleId: (j['vehicleId'] as String?) ?? '',
        start: DateTime.parse(j['start'] as String).toLocal(),
        startOdometer: ((j['startOdometer'] as num?) ?? 0).toDouble(),
        end: DateTime.parse(j['end'] as String).toLocal(),
        endOdometer: ((j['endOdometer'] as num?) ?? 0).toDouble(),
      );
}

class Trip {
  const Trip({
    required this.id,
    required this.vehicleId,
    required this.purpose,
    required this.categoryId,
    required this.countryCode,
    required this.startAt,
    this.endAt,
    this.startOdometer,
    this.endOdometer,
    this.distanceKm = 0,
    this.client = '',
    this.note = '',
    this.photoPath,
    this.fromAddress = '',
    this.toAddress = '',
    this.running = false,
  });

  final String id;
  final String vehicleId;
  final Purpose purpose;
  final String categoryId;

  /// The country whose rate applies to this trip. Held on the trip, not read
  /// from the vehicle at report time, so changing a vehicle's country later
  /// never rewrites history.
  final String countryCode;
  final DateTime startAt;
  final DateTime? endAt;
  final double? startOdometer;
  final double? endOdometer;
  final double distanceKm;
  final String client;
  final String note;
  final String? photoPath;
  final String fromAddress;
  final String toAddress;
  final bool running;

  Duration get duration =>
      (endAt ?? DateTime.now()).difference(startAt);

  /// The distance that counts: an odometer pair wins over a typed distance,
  /// because the odometer is the thing the driver actually read.
  double get effectiveKm {
    if (startOdometer != null && endOdometer != null && endOdometer! > startOdometer!) {
      return endOdometer! - startOdometer!;
    }
    return distanceKm;
  }

  Trip copyWith({
    String? vehicleId,
    Purpose? purpose,
    String? categoryId,
    String? countryCode,
    DateTime? startAt,
    DateTime? endAt,
    double? startOdometer,
    double? endOdometer,
    double? distanceKm,
    String? client,
    String? note,
    String? photoPath,
    String? fromAddress,
    String? toAddress,
    bool? running,
    bool clearEnd = false,
    bool clearOdometers = false,
  }) =>
      Trip(
        id: id,
        vehicleId: vehicleId ?? this.vehicleId,
        purpose: purpose ?? this.purpose,
        categoryId: categoryId ?? this.categoryId,
        countryCode: countryCode ?? this.countryCode,
        startAt: startAt ?? this.startAt,
        endAt: clearEnd ? null : (endAt ?? this.endAt),
        startOdometer:
            startOdometer ?? (clearOdometers ? null : this.startOdometer),
        endOdometer: endOdometer ?? (clearOdometers ? null : this.endOdometer),
        distanceKm: distanceKm ?? this.distanceKm,
        client: client ?? this.client,
        note: note ?? this.note,
        photoPath: photoPath ?? this.photoPath,
        fromAddress: fromAddress ?? this.fromAddress,
        toAddress: toAddress ?? this.toAddress,
        running: running ?? this.running,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'vehicleId': vehicleId,
        'purpose': purpose.name,
        'categoryId': categoryId,
        'countryCode': countryCode,
        'startAt': startAt.toIso8601String(),
        'endAt': endAt?.toIso8601String(),
        'startOdometer': startOdometer,
        'endOdometer': endOdometer,
        'distanceKm': distanceKm,
        'client': client,
        'note': note,
        'photoPath': photoPath,
        'fromAddress': fromAddress,
        'toAddress': toAddress,
        'running': running,
      };

  factory Trip.fromJson(Map<String, dynamic> j) => Trip(
        id: j['id'] as String,
        vehicleId: j['vehicleId'] as String,
        purpose: PurposeId.fromId((j['purpose'] as String?) ?? 'business'),
        categoryId: (j['categoryId'] as String?) ?? 'otherbusiness',
        countryCode: (j['countryCode'] as String?) ?? 'US',
        startAt: DateTime.parse(j['startAt'] as String).toLocal(),
        endAt: j['endAt'] == null
            ? null
            : DateTime.parse(j['endAt'] as String).toLocal(),
        startOdometer: (j['startOdometer'] as num?)?.toDouble(),
        endOdometer: (j['endOdometer'] as num?)?.toDouble(),
        distanceKm: ((j['distanceKm'] as num?) ?? 0).toDouble(),
        client: (j['client'] as String?) ?? '',
        note: (j['note'] as String?) ?? '',
        photoPath: j['photoPath'] as String?,
        fromAddress: (j['fromAddress'] as String?) ?? '',
        toAddress: (j['toAddress'] as String?) ?? '',
        running: (j['running'] as bool?) ?? false,
      );
}

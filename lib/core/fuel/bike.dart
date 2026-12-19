import '../geo.dart';

enum BikeType {
  motorcycle('Motorcycle', 35),
  scooter('Scooter', 45);

  const BikeType(this.label, this.typicalKmpl);
  final String label;

  /// Starting fuel economy until the fuel log has learned the real one
  /// (SDD, Fuel range: about 35 km/l for a 150 to 200 cc motorcycle).
  final double typicalKmpl;
}

/// The rider's bike. The odometer is the app's running estimate: the last
/// reading the rider typed (in the fuel log or here) plus every recorded ride
/// since.
class Bike {
  Bike({
    this.name = 'My bike',
    this.type = BikeType.motorcycle,
    this.tankL = 12,
    this.reserveL = 2,
    this.odometerKm = 0,
  });

  String name;
  BikeType type;
  double tankL, reserveL;
  double odometerKm;

  Map<String, dynamic> toJson() => {
    'name': name,
    'type': type.name,
    'tankL': tankL,
    'reserveL': reserveL,
    'odometerKm': odometerKm,
  };

  factory Bike.fromJson(Map<String, dynamic> j) => Bike(
    name: j['name'] as String? ?? 'My bike',
    type: BikeType.values.asNameMap()[j['type']] ?? BikeType.motorcycle,
    tankL: (j['tankL'] as num?)?.toDouble() ?? 12,
    reserveL: (j['reserveL'] as num?)?.toDouble() ?? 2,
    odometerKm: (j['odometerKm'] as num?)?.toDouble() ?? 0,
  );
}

/// One fill in the fuel and mileage log.
class FuelEntry {
  FuelEntry({
    required this.id,
    required this.date,
    required this.odometerKm,
    required this.litres,
    this.cost,
    this.fullTank = true,
  });

  final String id;
  final DateTime date;
  final double odometerKm, litres;
  final double? cost;
  final bool fullTank;

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'odometerKm': odometerKm,
    'litres': litres,
    if (cost != null) 'cost': cost,
    'fullTank': fullTank,
  };

  factory FuelEntry.fromJson(Map<String, dynamic> j) => FuelEntry(
    id: j['id'] as String,
    date: DateTime.parse(j['date'] as String),
    odometerKm: (j['odometerKm'] as num).toDouble(),
    litres: (j['litres'] as num).toDouble(),
    cost: (j['cost'] as num?)?.toDouble(),
    fullTank: j['fullTank'] as bool? ?? true,
  );
}

/// The bike's real km per litre from full-tank fills (the "fill to full"
/// method): distance between two full fills divided by every litre put in
/// after the first of them. Needs 2 or more full fills; null before that.
double? learnedKmpl(List<FuelEntry> log) {
  final fills = [...log]..sort((a, b) => a.odometerKm.compareTo(b.odometerKm));
  var km = 0.0, litres = 0.0;
  FuelEntry? lastFull;
  var since = 0.0;
  for (final f in fills) {
    if (lastFull != null) since += f.litres;
    if (f.fullTank) {
      if (lastFull != null && f.odometerKm > lastFull.odometerKm && since > 0) {
        km += f.odometerKm - lastFull.odometerKm;
        litres += since;
      }
      lastFull = f;
      since = 0;
    }
  }
  if (litres <= 0) return null;
  return km / litres;
}

/// Something to service every so many km and/or days.
class ServiceReminder {
  ServiceReminder({
    required this.id,
    required this.name,
    this.everyKm,
    this.everyDays,
    required this.lastKm,
    required this.lastDate,
  });

  final String id;
  String name;
  int? everyKm, everyDays;
  double lastKm;
  DateTime lastDate;

  /// km left (negative when overdue), or null if not by distance.
  double? kmLeft(double odometerKm) =>
      everyKm == null ? null : lastKm + everyKm! - odometerKm;

  int? daysLeft(DateTime now) => everyDays == null
      ? null
      : lastDate.add(Duration(days: everyDays!)).difference(now).inDays;

  /// Due within 10% of its interval (or 7 days), or overdue.
  bool isDue(double odometerKm, DateTime now) {
    final k = kmLeft(odometerKm), d = daysLeft(now);
    return (k != null && k <= everyKm! * 0.1) || (d != null && d <= 7);
  }

  String status(double odometerKm, DateTime now) {
    final k = kmLeft(odometerKm), d = daysLeft(now);
    final parts = <String>[
      if (k != null)
        k < 0 ? '${(-k).round()} km overdue' : 'in ${k.round()} km',
      if (d != null) d < 0 ? '${-d} days overdue' : 'in $d days',
    ];
    return parts.join(' or ');
  }

  void markDone(double odometerKm, DateTime now) {
    lastKm = odometerKm;
    lastDate = now;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (everyKm != null) 'everyKm': everyKm,
    if (everyDays != null) 'everyDays': everyDays,
    'lastKm': lastKm,
    'lastDate': lastDate.toIso8601String(),
  };

  factory ServiceReminder.fromJson(Map<String, dynamic> j) => ServiceReminder(
    id: j['id'] as String,
    name: j['name'] as String,
    everyKm: (j['everyKm'] as num?)?.toInt(),
    everyDays: (j['everyDays'] as num?)?.toInt(),
    lastKm: (j['lastKm'] as num).toDouble(),
    lastDate: DateTime.parse(j['lastDate'] as String),
  );
}

/// Where the bike was left.
class ParkingSpot {
  const ParkingSpot({required this.point, required this.time, this.note = ''});
  final GeoPoint point;
  final DateTime time;
  final String note;

  Map<String, dynamic> toJson() => {
    'lat': point.lat,
    'lng': point.lng,
    'time': time.toIso8601String(),
    'note': note,
  };

  factory ParkingSpot.fromJson(Map<String, dynamic> j) => ParkingSpot(
    point: GeoPoint.fromJson(j),
    time: DateTime.parse(j['time'] as String),
    note: j['note'] as String? ?? '',
  );
}

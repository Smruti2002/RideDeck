import 'package:flutter/foundation.dart';

import '../core/fuel/bike.dart';
import '../core/fuel/fuel_range.dart';
import '../core/geo.dart';
import '../core/ids.dart';
import '../services/ride/ride_store.dart';

/// Bike profile, fuel and mileage log, service reminders and the parking
/// spot (SDD, Ride capture, M2). All on the phone.
class GarageState extends ChangeNotifier {
  GarageState(this.store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final RideStore store;
  final DateTime Function() _clock;

  Bike bike = Bike();
  bool hasBike = false;
  List<FuelEntry> fuelLog = [];
  List<ServiceReminder> reminders = [];
  ParkingSpot? parking;

  /// Fuel left, from fills and ridden distance (M2b fuel range).
  late FuelTank tank = FuelTank(tankL: bike.tankL);

  /// Range now, with [rideKm] ridden since the tank was last updated (the
  /// ride in progress). Null until a fill or "tank is about …".
  double? rangeKm({double rideKm = 0}) {
    final r = tank.rangeKm(kmpl);
    if (r == null) return null;
    return (r - rideKm * 0.9).clamp(0, double.infinity).toDouble();
  }

  /// km per litre: the rider's own once the log has 2 full-tank fills,
  /// else the typical value for the bike type.
  double get kmpl => learnedKmpl(fuelLog) ?? bike.type.typicalKmpl;
  bool get kmplLearned => learnedKmpl(fuelLog) != null;

  List<ServiceReminder> get dueReminders => [
    for (final r in reminders)
      if (r.isDue(bike.odometerKm, _clock())) r,
  ];

  Future<void> load() async {
    final b = await store.getJson('bike');
    if (b is Map) {
      bike = Bike.fromJson(b.cast<String, dynamic>());
      hasBike = true;
    }
    final f = await store.getJson('fuelLog');
    if (f is List) {
      fuelLog = [
        for (final e in f)
          FuelEntry.fromJson((e as Map).cast<String, dynamic>()),
      ];
    }
    final r = await store.getJson('reminders');
    if (r is List) {
      reminders = [
        for (final e in r)
          ServiceReminder.fromJson((e as Map).cast<String, dynamic>()),
      ];
    }
    final t = await store.getJson('tank');
    tank = t is Map
        ? FuelTank.fromJson(t.cast<String, dynamic>())
        : FuelTank(tankL: bike.tankL);
    tank.tankL = bike.tankL;
    final p = await store.getJson('parking');
    if (p is Map) parking = ParkingSpot.fromJson(p.cast<String, dynamic>());
    notifyListeners();
  }

  Future<void> saveBike(Bike b) async {
    final first = !hasBike;
    bike = b;
    hasBike = true;
    tank.tankL = b.tankL;
    await store.putJson('bike', b.toJson());
    if (first && reminders.isEmpty) {
      // Common starting points; the rider edits or removes them.
      final now = _clock();
      reminders = [
        ServiceReminder(
          id: newId(),
          name: 'Engine oil',
          everyKm: 3000,
          everyDays: 180,
          lastKm: b.odometerKm,
          lastDate: now,
        ),
        ServiceReminder(
          id: newId(),
          name: 'Chain clean and lube',
          everyKm: 500,
          lastKm: b.odometerKm,
          lastDate: now,
        ),
      ];
      await _saveReminders();
    }
    notifyListeners();
  }

  /// Adds a fill. Its odometer reading becomes the bike's.
  Future<void> addFuel({
    required double odometerKm,
    required double litres,
    double? cost,
    bool fullTank = true,
    DateTime? date,
  }) async {
    fuelLog.add(
      FuelEntry(
        id: newId(),
        date: date ?? _clock(),
        odometerKm: odometerKm,
        litres: litres,
        cost: cost,
        fullTank: fullTank,
      ),
    );
    fuelLog.sort((a, b) => a.odometerKm.compareTo(b.odometerKm));
    if (odometerKm >= bike.odometerKm || !hasBike) {
      bike.odometerKm = odometerKm;
      hasBike = true;
      await store.putJson('bike', bike.toJson());
    }
    tank.tankL = bike.tankL;
    tank.fill(litres, full: fullTank);
    await store.putJson('tank', tank.toJson());
    await _saveFuel();
    notifyListeners();
  }

  /// "Tank is about half" (0..1).
  Future<void> setTankFraction(double f) async {
    tank.tankL = bike.tankL;
    tank.setFraction(f);
    await store.putJson('tank', tank.toJson());
    notifyListeners();
  }

  Future<void> removeFuel(String id) async {
    fuelLog.removeWhere((e) => e.id == id);
    await _saveFuel();
    notifyListeners();
  }

  Future<void> _saveFuel() =>
      store.putJson('fuelLog', [for (final e in fuelLog) e.toJson()]);

  Future<void> addReminder(String name, {int? everyKm, int? everyDays}) async {
    reminders.add(
      ServiceReminder(
        id: newId(),
        name: name,
        everyKm: everyKm,
        everyDays: everyDays,
        lastKm: bike.odometerKm,
        lastDate: _clock(),
      ),
    );
    await _saveReminders();
    notifyListeners();
  }

  Future<void> markServiced(String id) async {
    for (final r in reminders) {
      if (r.id == id) r.markDone(bike.odometerKm, _clock());
    }
    await _saveReminders();
    notifyListeners();
  }

  Future<void> removeReminder(String id) async {
    reminders.removeWhere((r) => r.id == id);
    await _saveReminders();
    notifyListeners();
  }

  Future<void> _saveReminders() =>
      store.putJson('reminders', [for (final r in reminders) r.toJson()]);

  /// A recorded ride adds its distance to the odometer estimate.
  Future<void> addRideDistance(double km) async {
    if (km <= 0) return;
    bike.odometerKm += km;
    tank.ride(km, kmpl);
    await store.putJson('tank', tank.toJson());
    if (hasBike) await store.putJson('bike', bike.toJson());
    notifyListeners();
  }

  Future<void> park(GeoPoint p, {String note = ''}) async {
    parking = ParkingSpot(point: p, time: _clock(), note: note);
    await store.putJson('parking', parking!.toJson());
    notifyListeners();
  }

  Future<void> clearParking() async {
    parking = null;
    await store.putJson('parking', null);
    notifyListeners();
  }
}

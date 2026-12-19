import 'package:flutter/foundation.dart';

import '../core/fuel/bike.dart';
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
    final p = await store.getJson('parking');
    if (p is Map) parking = ParkingSpot.fromJson(p.cast<String, dynamic>());
    notifyListeners();
  }

  Future<void> saveBike(Bike b) async {
    final first = !hasBike;
    bike = b;
    hasBike = true;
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
    await _saveFuel();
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

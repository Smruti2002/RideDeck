import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/fix.dart';
import 'package:ridedeck/core/geo.dart';
import 'package:ridedeck/services/ride/ride_store.dart';
import 'package:ridedeck/state/garage_state.dart';
import 'package:ridedeck/state/ride_state.dart';

import 'sim.dart';

const start = GeoPoint(12.9716, 77.5946);

void main() {
  late StreamController<Fix> fixes;
  late MemoryRideStore store;
  late List<bool> fg;
  late RideController rides;
  int? free;

  setUp(() {
    fixes = StreamController<Fix>.broadcast(sync: true);
    store = MemoryRideStore();
    fg = [];
    free = null;
    rides = RideController(
      store: store,
      fixes: fixes.stream,
      onRecordingChanged: fg.add,
      freeBytes: () async => free,
    );
  });

  void play(Sim s, [int from = 0]) {
    for (final f in s.fixes.skip(from)) {
      fixes.add(f);
    }
  }

  test('records, saves points and ends with stats', () async {
    await rides.start(destinationName: 'Nandi Hills');
    expect(fg, [true]);
    final s = Sim(start)
      ..ride(5000, kmh: 40)
      ..wait(300)
      ..ride(5000, kmh: 50);
    play(s);
    final r = await rides.end();
    expect(fg, [true, false]);
    expect(r!.status, RideStatus.done);
    expect(r.stats.distanceM, closeTo(10000, 100));
    expect(r.stops, hasLength(1));
    final saved = await store.ride(r.id);
    expect(saved!.stats.distanceM, closeTo(r.stats.distanceM, 0.01));
    expect((await store.points(r.id)).length, s.fixes.length);
    expect((await store.rides()).single.title, 'To Nandi Hills');
  });

  test('pause leaves a gap and ignores fixes', () async {
    await rides.start();
    final s = Sim(start)..ride(2000, kmh: 40);
    play(s);
    await rides.pause();
    expect(fg.last, isFalse);
    final n = s.fixes.length;
    s.ride(3000, kmh: 40); // ridden while paused
    play(s, n);
    await rides.resume();
    final m = s.fixes.length;
    s.ride(2000, kmh: 40);
    play(s, m);
    final r = await rides.end();
    expect(r!.stats.distanceM, closeTo(4000, 60));
    final pts = await store.points(r.id);
    expect(pts.where((p) => p.gapBefore).length, 2);
  });

  test('a ride left open after the app was killed can resume', () async {
    await rides.start();
    final s = Sim(start)..ride(3000, kmh: 40);
    play(s);
    // Force the last batch to the database, as the 15 s flush would.
    await rides.pause();
    await rides.resume();
    // The app dies here. A new controller finds the ride.
    final again = RideController(store: store, fixes: fixes.stream);
    await again.load();
    expect(again.resumable, isNotNull);
    rides.dispose();
    await again.resumeUnfinished();
    expect(again.recording, isTrue);
    expect(again.stats!.distanceM, closeTo(3000, 40));
    final n = s.fixes.length;
    s.ride(2000, kmh: 40);
    play(s, n);
    final r = await again.end();
    expect(r!.stats.distanceM, closeTo(5000, 60));
    expect(await store.unfinished(), isNull);
  });

  test('low storage stops track points but keeps stats', () async {
    free = 50 * 1024 * 1024;
    await rides.start();
    await Future<void>.delayed(Duration.zero);
    expect(rides.lowStorage, isTrue);
    play(Sim(start)..ride(2000, kmh: 40));
    final r = await rides.end();
    expect(r!.pointsDropped, isTrue);
    expect(r.stats.distanceM, closeTo(2000, 40));
    expect(await store.points(r.id), isEmpty);
  });

  test('battery under 5% ends and saves the ride', () async {
    await rides.start();
    play(Sim(start)..ride(1000, kmh: 40));
    await rides.onBattery(10, false);
    expect(rides.active, isTrue);
    await rides.onBattery(4, true);
    expect(rides.active, isTrue);
    await rides.onBattery(4, false);
    expect(rides.active, isFalse);
    expect((await store.rides()).single.status, RideStatus.done);
  });

  test('ending a ride moves the odometer and saves the parking spot', () async {
    final garage = GarageState(store);
    final r2 = RideController(
      store: store,
      fixes: fixes.stream,
      onRideEnded: (r, last) {
        garage.addRideDistance(r.stats.distanceM / 1000);
        if (last != null) garage.park(last);
      },
    );
    rides.dispose();
    await garage.addFuel(odometerKm: 12000, litres: 9);
    await r2.start();
    play(Sim(start)..ride(10000, kmh: 50));
    await r2.end();
    await Future<void>.delayed(Duration.zero);
    expect(garage.bike.odometerKm, closeTo(12010, 0.2));
    expect(garage.parking, isNotNull);
    final g2 = GarageState(store);
    await g2.load();
    expect(g2.bike.odometerKm, closeTo(12010, 0.2));
    expect(g2.fuelLog, hasLength(1));
  });
}

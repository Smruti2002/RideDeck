import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/geo.dart';
import 'package:ridedeck/core/ride/ride_analyzer.dart';
import 'package:ridedeck/core/ride/track.dart';

import 'sim.dart';

const start = GeoPoint(12.9716, 77.5946);

RideAnalyzer run(Sim s) {
  final a = RideAnalyzer();
  for (final f in s.fixes) {
    a.add(f);
  }
  a.finish();
  return a;
}

void main() {
  group('distance (testing layer 2: within 1% of the track)', () {
    test('a clean 20 km ride with turns', () {
      final s = Sim(start)
        ..ride(5000, kmh: 45, bearing: 90)
        ..ride(5000, kmh: 60, bearing: 10)
        ..ride(4000, kmh: 30, bearing: 200)
        ..ride(6000, kmh: 70, bearing: 120);
      final a = run(s);
      expect(a.stats.distanceM, closeTo(s.travelledM, s.travelledM * 0.01));
    });

    test('noisy GPS (5 m) at city speed stays within 1%', () {
      final s = Sim(start, seed: 7)..noiseM = 5;
      s.ride(10000, kmh: 35, bearing: 45);
      final a = run(s);
      // Noise adds a little zig-zag; the filter must not let it run away.
      expect(a.stats.distanceM, closeTo(s.travelledM, s.travelledM * 0.01));
    });

    test('standing still with jitter adds nothing', () {
      final s = Sim(start)..wait(600, jitterM: 8);
      expect(run(s).stats.distanceM, lessThan(1));
    });

    test('jumps and inaccurate fixes are dropped', () {
      final s = Sim(start)
        ..ride(2000, kmh: 40)
        ..jump(800)
        ..badFix()
        ..ride(2000, kmh: 40);
      final a = run(s);
      expect(a.stats.distanceM, closeTo(4000, 40));
    });

    test('a tunnel is joined with a straight line when believable', () {
      final s = Sim(start)
        ..ride(2000, kmh: 50, bearing: 0)
        ..tunnel(60, kmh: 50)
        ..ride(2000, kmh: 50);
      final a = run(s);
      expect(a.stats.distanceM, closeTo(s.travelledM, 40));
    });

    test('an unbelievable gap is left as a gap', () {
      final s = Sim(start)..ride(1000, kmh: 40);
      final f = TrackFilter();
      for (final x in s.fixes) {
        f.add(x);
      }
      // 20 km in 60 s after a silence is 1,200 km/h.
      final far = s.fixes.last;
      final v = f.add(
        far.copyWith(
          point: offsetPoint(far.point, 0, 20000),
          time: far.time.add(const Duration(seconds: 60)),
        ),
      );
      expect(v, FixVerdict.gap);
    });
  });

  group('stops and traffic (SDD, Stop detection)', () {
    test('a 15 minute tea stop is one stop', () {
      final s = Sim(start)
        ..ride(3000, kmh: 40)
        ..wait(15 * 60)
        ..ride(3000, kmh: 40);
      final a = run(s);
      expect(a.stops, hasLength(1));
      expect(a.stops.first.duration.inMinutes, inInclusiveRange(14, 15));
      expect(a.stats.stoppedS, closeTo(900, 10));
      expect(a.stats.trafficS, lessThan(10));
    });

    test('signals under 2 minutes are traffic time, not stops', () {
      final s = Sim(start)
        ..ride(1000, kmh: 40)
        ..wait(90)
        ..ride(1000, kmh: 40)
        ..wait(45)
        ..ride(1000, kmh: 40);
      final a = run(s);
      expect(a.stops, isEmpty);
      expect(a.stats.trafficS, closeTo(135, 5));
    });

    test('a jam that creeps forward is traffic time', () {
      final s = Sim(start)
        ..ride(1000, kmh: 40)
        ..jam(cycles: 8, haltS: 40, creepM: 35)
        ..ride(1000, kmh: 40);
      final a = run(s);
      expect(a.stops, isEmpty);
      // 8 halts of 40 s plus most of the creeping.
      expect(a.stats.trafficS, greaterThan(8 * 40));
      expect(a.stats.distanceM, closeTo(s.travelledM, s.travelledM * 0.01));
    });

    test('stops within 50 m merge', () {
      final s = Sim(start)
        ..ride(2000, kmh: 40)
        ..wait(200)
        ..ride(40, kmh: 5)
        ..wait(200)
        ..ride(2000, kmh: 40);
      final a = run(s);
      expect(a.stops, hasLength(1));
      expect(a.stops.first.duration.inSeconds, greaterThan(400));
    });

    test('total time is moving + traffic + stopped', () {
      final s = Sim(start)
        ..ride(3000, kmh: 40)
        ..wait(300)
        ..ride(1000, kmh: 40)
        ..wait(60)
        ..ride(1000, kmh: 40);
      final a = run(s);
      final elapsed = s.fixes.last.time.difference(s.fixes.first.time);
      expect(a.stats.totalS, closeTo(elapsed.inSeconds, 2));
      expect(a.stats.movingAvgKmh, closeTo(40, 1));
      expect(a.stats.avgKmh, lessThan(a.stats.movingAvgKmh));
    });
  });

  test('a receiver that reports no speed (emulator GPS) still counts', () {
    final s = Sim(start, seed: 3)
      ..ride(3000, kmh: 30)
      ..wait(300, jitterM: 4)
      ..ride(3000, kmh: 30);
    final a = RideAnalyzer();
    for (final f in s.fixes) {
      a.add(f.copyWith(speedMs: 0));
    }
    a.finish();
    expect(a.stats.distanceM, closeTo(6000, 60));
    expect(a.stops, hasLength(1));
    expect(a.stats.movingS, closeTo(720, 30));
  });

  test('max speed ignores a single spike', () {
    final s = Sim(start)..ride(2000, kmh: 60);
    final fixes = [...s.fixes];
    fixes[50] = fixes[50].copyWith(speedMs: 70); // 252 km/h
    final a = RideAnalyzer();
    for (final f in fixes) {
      a.add(f);
    }
    expect(a.stats.maxSpeedKmh, closeTo(60, 1));
  });

  test('elevation gain counts climbs, not GPS noise', () {
    final s = Sim(start)..ride(5000, kmh: 30, climbM: 300);
    final a = run(s);
    expect(a.stats.elevationGainM, closeTo(300, 10));
    final flat = Sim(start)..ride(5000, kmh: 30);
    expect(run(flat).stats.elevationGainM, 0);
  });

  test('replay from stored points gives the same stats', () {
    final s = Sim(start)
      ..ride(3000, kmh: 40)
      ..wait(200)
      ..ride(3000, kmh: 40);
    final live = run(s);
    final pts = [for (final f in s.fixes) TrackPoint.fromFix(f)];
    final again = RideAnalyzer.replay(pts);
    expect(again.stats.distanceM, closeTo(live.stats.distanceM, 0.01));
    expect(again.stops.length, live.stops.length);
  });
}

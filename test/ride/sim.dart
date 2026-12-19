import 'dart:math' as math;

import 'package:ridedeck/core/fix.dart';
import 'package:ridedeck/core/geo.dart';

/// Builds simulated GPS fixes, one per second, for ride tests.
class Sim {
  Sim(this.pos, {DateTime? start, int seed = 1})
    : t = start ?? DateTime.utc(2026, 12, 20, 6),
      _rnd = math.Random(seed);

  GeoPoint pos;
  DateTime t;
  double heading = 90;
  double altitude = 900;
  final math.Random _rnd;
  final List<Fix> fixes = [];

  /// Ideal distance actually travelled.
  double travelledM = 0;

  /// GPS position noise in metres (each fix).
  double noiseM = 0;

  Fix _fix(double speedMs, {double acc = 5}) {
    var p = pos;
    if (noiseM > 0) {
      p = offsetPoint(p, _rnd.nextDouble() * 360, _rnd.nextDouble() * noiseM);
    }
    final f = Fix(
      point: p,
      time: t,
      speedMs: speedMs,
      headingDeg: heading,
      accuracyM: acc,
      altitudeM: altitude,
    );
    fixes.add(f);
    return f;
  }

  /// Rides [meters] on [bearing] at [kmh].
  Sim ride(
    double meters, {
    double kmh = 40,
    double? bearing,
    double climbM = 0,
  }) {
    if (bearing != null) heading = bearing;
    final v = kmh / 3.6;
    final steps = (meters / v).ceil();
    final step = meters / steps;
    for (var i = 0; i < steps; i++) {
      pos = offsetPoint(pos, heading, step);
      travelledM += step;
      altitude += climbM / steps;
      t = t.add(const Duration(seconds: 1));
      _fix(v);
    }
    return this;
  }

  /// Stands still for [seconds], with GPS jitter of a few metres.
  Sim wait(int seconds, {double jitterM = 4}) {
    final home = pos;
    for (var i = 0; i < seconds; i++) {
      t = t.add(const Duration(seconds: 1));
      pos = jitterM == 0
          ? home
          : offsetPoint(
              home,
              _rnd.nextDouble() * 360,
              _rnd.nextDouble() * jitterM,
            );
      _fix(0);
    }
    pos = home;
    return this;
  }

  /// No fixes for [seconds] while the bike rides on at [kmh] (tunnel).
  Sim tunnel(int seconds, {double kmh = 40}) {
    final d = kmh / 3.6 * seconds;
    pos = offsetPoint(pos, heading, d);
    travelledM += d;
    t = t.add(Duration(seconds: seconds));
    return this;
  }

  /// One fix far away (a reflection), then back.
  Sim jump(double meters) {
    t = t.add(const Duration(seconds: 1));
    final far = offsetPoint(pos, heading + 90, meters);
    fixes.add(Fix(point: far, time: t, speedMs: 11, accuracyM: 8));
    return this;
  }

  /// One fix with bad accuracy.
  Sim badFix() {
    t = t.add(const Duration(seconds: 1));
    final far = offsetPoint(pos, heading + 90, 300);
    fixes.add(Fix(point: far, time: t, speedMs: 11, accuracyM: 120));
    return this;
  }

  /// Stop-and-go traffic: halts and creeps.
  Sim jam({int cycles = 6, int haltS = 20, double creepM = 25}) {
    for (var i = 0; i < cycles; i++) {
      wait(haltS, jitterM: 2);
      ride(creepM, kmh: 6);
    }
    return this;
  }
}

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/safety/crash_detector.dart';

/// Drives a detector with 100 Hz accelerometer samples and 1 Hz GPS.
class Rig {
  Rig({bool recording = true}) {
    d.recording = recording;
  }
  final d = CrashDetector();
  DateTime t = DateTime.utc(2026, 12, 20, 6);
  bool crashed = false;

  /// Phone upright on the bars: gravity on y.
  List<double> g = [0, 9.81, 0];

  void step({double extraG = 0, double? kmh, double noise = 0.3, int ms = 10}) {
    t = t.add(Duration(milliseconds: ms));
    final r = math.Random(t.microsecondsSinceEpoch);
    final n = () => (r.nextDouble() - 0.5) * noise * 2;
    final x = g[0] + n(), y = g[1] + extraG * 9.81 + n(), z = g[2] + n();
    if (d.onAccel(t, x, y, z)) crashed = true;
    if (kmh != null && t.millisecond < ms) d.onSpeed(t, kmh);
  }

  void ride(double seconds, double kmh, {double noise = 0.6}) {
    for (var i = 0; i < seconds * 100; i++) {
      step(kmh: kmh, noise: noise);
    }
  }

  /// An impact of [g] lasting [ms].
  void hit(double gForce, int ms, double kmh) {
    for (var i = 0; i < ms / 10; i++) {
      step(extraG: gForce, kmh: kmh);
    }
  }

  void lieStill(double seconds, {double kmh = 0, double noise = 0.05}) {
    for (var i = 0; i < seconds * 100; i++) {
      step(kmh: kmh, noise: noise);
    }
  }
}

void main() {
  test('impact at speed, sudden stop and stillness is a crash', () {
    final r = Rig()..ride(15, 40);
    r.hit(6, 80, 40);
    r.lieStill(12);
    expect(r.crashed, isTrue);
    expect(r.d.phase, CrashPhase.crash);
  });

  test('a phone that ends up on its side counts even if it moves a bit', () {
    final r = Rig()..ride(15, 40);
    r.hit(6, 80, 40);
    r.g = [9.81, 0, 0]; // lying on its side
    r.lieStill(12, noise: 1.5);
    expect(r.crashed, isTrue);
  });

  test('pothole: short spike, bike keeps going', () {
    final r = Rig()..ride(15, 40);
    r.hit(6, 30, 40); // under 50 ms
    r.ride(20, 40);
    expect(r.crashed, isFalse);
    r.hit(6, 80, 40); // long enough, but no stop
    r.ride(20, 40);
    expect(r.crashed, isFalse);
  });

  test('hard braking and riding on is not a crash', () {
    final r = Rig()..ride(15, 50);
    r.hit(5, 60, 50);
    r.lieStill(3, kmh: 2);
    r.ride(10, 25);
    expect(r.crashed, isFalse);
  });

  test('not armed when slow, parked or not recording', () {
    final slow = Rig()..ride(15, 12);
    slow.hit(8, 100, 12);
    slow.lieStill(12);
    expect(slow.crashed, isFalse, reason: 'under 15 km/h');

    final parked = Rig()..lieStill(20);
    parked.hit(8, 100, 0);
    parked.lieStill(12);
    expect(parked.crashed, isFalse, reason: 'dropped at home');

    final off = Rig(recording: false)..ride(15, 40);
    off.hit(8, 100, 40);
    off.lieStill(12);
    expect(off.crashed, isFalse, reason: 'no ride recording');
  });

  test('just armed: needs 10 s above 15 km/h', () {
    final r = Rig()..ride(5, 40);
    r.hit(8, 100, 40);
    r.lieStill(12);
    expect(r.crashed, isFalse);
  });

  test('picked up and carried after a fall is not confirmed', () {
    final r = Rig()..ride(15, 40);
    r.hit(6, 80, 40);
    r.lieStill(12, noise: 15); // carried around, upright
    expect(r.crashed, isFalse);
  });
}

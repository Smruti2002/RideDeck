import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/nav/off_route.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 20, 6);
  DateTime at(int s) => t0.add(Duration(seconds: s));

  test('more than 50 m away for 10 s makes the rider off route', () {
    final d = OffRouteDetector();
    for (var s = 0; s < 10; s++) {
      expect(d.addFix(offsetM: 80, at: at(s)), isFalse, reason: 's=$s');
      expect(d.offRoute, isFalse);
    }
    expect(d.addFix(offsetM: 80, at: at(10)), isTrue);
    expect(d.offRoute, isTrue);
    // Fires once, not on every fix after.
    expect(d.addFix(offsetM: 80, at: at(11)), isFalse);
  });

  test('50 m exactly is still on the route', () {
    final d = OffRouteDetector();
    for (var s = 0; s <= 30; s++) {
      d.addFix(offsetM: 50, at: at(s));
    }
    expect(d.offRoute, isFalse);
  });

  test('coming back within 50 m restarts the 10 s', () {
    final d = OffRouteDetector();
    for (var s = 0; s < 8; s++) {
      d.addFix(offsetM: 70, at: at(s));
    }
    d.addFix(offsetM: 20, at: at(8));
    for (var s = 9; s < 18; s++) {
      expect(d.addFix(offsetM: 70, at: at(s)), isFalse);
    }
    expect(d.addFix(offsetM: 70, at: at(19)), isTrue);
  });

  test('bad fixes are ignored', () {
    final d = OffRouteDetector();
    for (var s = 0; s <= 20; s++) {
      d.addFix(offsetM: 300, at: at(s), accuracyM: 120);
    }
    expect(d.offRoute, isFalse);
  });

  test('new routes are fetched at most once every 30 s', () {
    final d = OffRouteDetector();
    expect(d.canReroute(at(0)), isTrue);
    d.markRerouted(at(0));
    expect(d.canReroute(at(29)), isFalse);
    expect(d.waitBeforeReroute(at(20)), const Duration(seconds: 10));
    expect(d.canReroute(at(30)), isTrue);
  });

  test('"Keep my way" stays quiet until the rider leaves the line again', () {
    final d = OffRouteDetector();
    for (var s = 0; s <= 10; s++) {
      d.addFix(offsetM: 90, at: at(s));
    }
    d.dismiss();
    for (var s = 11; s < 60; s++) {
      expect(d.addFix(offsetM: 90, at: at(s)), isFalse);
    }
    d.addFix(offsetM: 10, at: at(60));
    for (var s = 61; s < 71; s++) {
      d.addFix(offsetM: 90, at: at(s));
    }
    expect(d.addFix(offsetM: 90, at: at(71)), isTrue);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/trip_meter.dart';

void main() {
  test('haversine ~111.2 km per degree of latitude', () {
    expect(haversineMeters(0, 0, 1, 0), closeTo(111195, 100));
  });

  test('accumulates distance and max speed', () {
    final m = TripMeter();
    m.addFix(0, 0, 10, 5);
    m.addFix(0.001, 0, 10, 5); // ~111 m
    expect(m.distanceM, closeTo(111.2, 1));
    expect(m.maxSpeedKmh, closeTo(36, 0.01));
  });

  test('ignores poor accuracy and stationary jitter', () {
    final m = TripMeter();
    m.addFix(0, 0, 10, 5);
    m.addFix(0.01, 0, 10, 100); // inaccurate, skipped
    m.addFix(0.0001, 0, 0.2, 5); // below min speed, no distance
    expect(m.distanceM, 0);
  });

  test('reset clears everything', () {
    final m = TripMeter()..addFix(0, 0, 5, 5);
    m.addFix(0.001, 0, 5, 5);
    m.reset();
    expect(m.distanceM, 0);
    expect(m.maxSpeedKmh, 0);
  });
}

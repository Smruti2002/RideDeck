import 'geo.dart';

/// One GPS fix, independent of the location plugin.
class Fix {
  const Fix({
    required this.point,
    required this.time,
    this.speedMs = 0,
    this.headingDeg = 0,
    this.accuracyM = 0,
  });

  final GeoPoint point;
  final DateTime time;
  final double speedMs, headingDeg, accuracyM;

  double get speedKmh => speedMs * 3.6;
}

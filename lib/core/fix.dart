import 'geo.dart';

/// One GPS fix, independent of the location plugin.
class Fix {
  const Fix({
    required this.point,
    required this.time,
    this.speedMs = 0,
    this.headingDeg = 0,
    this.accuracyM = 0,
    this.altitudeM,
    this.mocked = false,
  });

  final GeoPoint point;
  final DateTime time;
  final double speedMs, headingDeg, accuracyM;

  /// Height above sea level, when the receiver reports one.
  final double? altitudeM;

  /// Came from a mock-location app (rides get flagged).
  final bool mocked;

  double get speedKmh => speedMs * 3.6;

  Fix copyWith({GeoPoint? point, DateTime? time, double? speedMs}) => Fix(
    point: point ?? this.point,
    time: time ?? this.time,
    speedMs: speedMs ?? this.speedMs,
    headingDeg: headingDeg,
    accuracyM: accuracyM,
    altitudeM: altitudeM,
    mocked: mocked,
  );
}

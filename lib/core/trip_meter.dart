import 'geo.dart';

export 'geo.dart' show haversineMeters;

/// Simple trip meter for the dashboard. (Full ride recording is milestone M2.)
/// Ignores fixes with poor accuracy and jitter while stationary.
class TripMeter {
  TripMeter({this.maxAccuracyM = 30, this.minSpeedMs = 0.8});

  final double maxAccuracyM;
  final double minSpeedMs;
  double distanceM = 0;
  double maxSpeedKmh = 0;
  double? _lat, _lon;

  void reset() {
    distanceM = 0;
    maxSpeedKmh = 0;
    _lat = _lon = null;
  }

  double get distanceKm => distanceM / 1000;

  /// Adds a GPS fix. [speedMs] is the receiver-reported speed in m/s.
  void addFix(double lat, double lon, double speedMs, double accuracyM) {
    if (accuracyM > maxAccuracyM) return;
    if (_lat != null && speedMs >= minSpeedMs) {
      distanceM += haversineMeters(_lat!, _lon!, lat, lon);
    }
    _lat = lat;
    _lon = lon;
    final kmh = speedMs * 3.6;
    if (kmh > maxSpeedKmh) maxSpeedKmh = kmh;
  }
}

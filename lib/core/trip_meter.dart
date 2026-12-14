import 'dart:math' as math;

double haversineMeters(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1), dLon = rad(lon2 - lon1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.pow(math.sin(dLon / 2), 2);
  return 2 * r * math.asin(math.min(1.0, math.sqrt(a)));
}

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

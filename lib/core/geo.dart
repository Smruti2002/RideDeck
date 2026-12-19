import 'dart:math' as math;

/// A latitude/longitude pair in degrees. Plain Dart so `core` stays free of
/// plugin types; the map layer converts to its own LatLng.
class GeoPoint {
  const GeoPoint(this.lat, this.lng);
  final double lat, lng;

  Map<String, double> toJson() => {'lat': lat, 'lng': lng};
  factory GeoPoint.fromJson(Map<String, dynamic> j) =>
      GeoPoint((j['lat'] as num).toDouble(), (j['lng'] as num).toDouble());

  @override
  bool operator ==(Object other) =>
      other is GeoPoint && other.lat == lat && other.lng == lng;
  @override
  int get hashCode => Object.hash(lat, lng);
  @override
  String toString() => 'GeoPoint($lat, $lng)';
}

const double earthRadiusM = 6371000.0;
double _rad(double d) => d * math.pi / 180;
double _deg(double r) => r * 180 / math.pi;

double haversineMeters(double lat1, double lon1, double lat2, double lon2) {
  final dLat = _rad(lat2 - lat1), dLon = _rad(lon2 - lon1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(_rad(lat1)) *
          math.cos(_rad(lat2)) *
          math.pow(math.sin(dLon / 2), 2);
  return 2 * earthRadiusM * math.asin(math.min(1.0, math.sqrt(a)));
}

double distanceM(GeoPoint a, GeoPoint b) =>
    haversineMeters(a.lat, a.lng, b.lat, b.lng);

/// Initial bearing from [a] to [b], degrees clockwise from north, 0..360.
double bearingDeg(GeoPoint a, GeoPoint b) {
  final p1 = _rad(a.lat), p2 = _rad(b.lat), dl = _rad(b.lng - a.lng);
  final y = math.sin(dl) * math.cos(p2);
  final x =
      math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl);
  return (_deg(math.atan2(y, x)) + 360) % 360;
}

/// The point [meters] from [from] along [bearing] degrees.
GeoPoint offsetPoint(GeoPoint from, double bearing, double meters) {
  final d = meters / earthRadiusM, b = _rad(bearing);
  final p1 = _rad(from.lat), l1 = _rad(from.lng);
  final p2 = math.asin(
    math.sin(p1) * math.cos(d) + math.cos(p1) * math.sin(d) * math.cos(b),
  );
  final l2 =
      l1 +
      math.atan2(
        math.sin(b) * math.sin(d) * math.cos(p1),
        math.cos(d) - math.sin(p1) * math.sin(p2),
      );
  return GeoPoint(_deg(p2), (_deg(l2) + 540) % 360 - 180);
}

/// Linear interpolation between two nearby points.
GeoPoint lerpPoint(GeoPoint a, GeoPoint b, double t) =>
    GeoPoint(a.lat + (b.lat - a.lat) * t, a.lng + (b.lng - a.lng) * t);

/// Where a point falls on a segment: [t] in 0..1 along it and the distance
/// from the point to that spot. Uses a local flat projection, which is exact
/// enough for road segments (a few km at most).
({double t, double distM}) projectOnSegment(
  GeoPoint p,
  GeoPoint a,
  GeoPoint b,
) {
  final k = math.cos(_rad(p.lat));
  final ax = (a.lng - p.lng) * k, ay = a.lat - p.lat;
  final bx = (b.lng - p.lng) * k, by = b.lat - p.lat;
  final dx = bx - ax, dy = by - ay;
  final len2 = dx * dx + dy * dy;
  var t = len2 == 0 ? 0.0 : -(ax * dx + ay * dy) / len2;
  t = t.clamp(0.0, 1.0);
  final q = lerpPoint(a, b, t);
  return (t: t, distM: distanceM(p, q));
}

/// A bounding box in degrees.
class GeoBounds {
  const GeoBounds(this.south, this.west, this.north, this.east);
  final double south, west, north, east;

  static GeoBounds around(Iterable<GeoPoint> pts) {
    var s = 90.0, w = 180.0, n = -90.0, e = -180.0;
    for (final p in pts) {
      s = math.min(s, p.lat);
      n = math.max(n, p.lat);
      w = math.min(w, p.lng);
      e = math.max(e, p.lng);
    }
    return GeoBounds(s, w, n, e);
  }

  /// Grown by [meters] on every side.
  GeoBounds expand(double meters) {
    final dLat = _deg(meters / earthRadiusM);
    final midLat = (south + north) / 2;
    final dLng = dLat / math.max(0.01, math.cos(_rad(midLat)));
    return GeoBounds(
      math.max(-85.0, south - dLat),
      math.max(-180.0, west - dLng),
      math.min(85.0, north + dLat),
      math.min(180.0, east + dLng),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is GeoBounds &&
      other.south == south &&
      other.west == west &&
      other.north == north &&
      other.east == east;
  @override
  int get hashCode => Object.hash(south, west, north, east);

  bool contains(GeoPoint p) =>
      p.lat >= south && p.lat <= north && p.lng >= west && p.lng <= east;

  Map<String, double> toJson() => {
    's': south,
    'w': west,
    'n': north,
    'e': east,
  };
  factory GeoBounds.fromJson(Map<String, dynamic> j) => GeoBounds(
    (j['s'] as num).toDouble(),
    (j['w'] as num).toDouble(),
    (j['n'] as num).toDouble(),
    (j['e'] as num).toDouble(),
  );
}

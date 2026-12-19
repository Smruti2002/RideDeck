import 'dart:math' as math;

import '../core/fix.dart';
import '../core/geo.dart';
import '../core/nav/polyline.dart';
import '../core/nav/route.dart';

/// A made-up but realistic ride in north-east Bengaluru, in Valhalla's own
/// response format, with one of each kind of turn the banner must handle:
/// left, right, slight right, a roundabout exit, keep left with lane data,
/// and arrival. Used by unit tests, the emulator gate tests and the GPX
/// files in test_data/gpx (see tool/make_gpx.dart).
class FixtureRoute {
  /// Corners of the route, with the maneuver that happens at each one.
  static const corners = <(GeoPoint, int, String, int)>[
    // (point, Valhalla type, street after it, roundabout exit)
    (GeoPoint(12.97190, 77.64120), 1, '12th Main Road', 0),
    (GeoPoint(12.97900, 77.64120), 15, '100 Feet Road', 0),
    (GeoPoint(12.97900, 77.63000), 10, 'CMH Road', 0),
    (GeoPoint(12.98800, 77.63000), 9, 'Old Madras Road', 0),
    (GeoPoint(12.99500, 77.63600), 26, 'Ulsoor Road', 2),
    (GeoPoint(13.00500, 77.63600), 24, 'Hennur Flyover', 0),
    (GeoPoint(13.01500, 77.63200), 10, 'Hennur Main Road', 0),
    (GeoPoint(13.01500, 77.64500), 4, '', 0),
  ];

  static const destinationName = 'Hennur Cafe';
  static const destination = Place(
    name: destinationName,
    detail: 'Hennur Main Road, Bengaluru',
    point: GeoPoint(13.01500, 77.64500),
    id: 'fixture:hennur',
  );

  /// The banner line expected after each corner is passed, in order (the
  /// maneuver at corner i+1).
  static const expectedBanners = [
    'Left onto 100 Feet Road',
    'Right onto CMH Road',
    'Bear right onto Old Madras Road',
    'Roundabout, 2nd exit onto Ulsoor Road',
    'Keep left onto Hennur Flyover',
    'Right onto Hennur Main Road',
    'Arrive at $destinationName',
  ];

  /// Riding speed for times and GPX, 30 km/h.
  static const speedMs = 30 / 3.6;

  /// Shape every ~20 m, like a real router.
  static List<GeoPoint> densify(List<GeoPoint> pts, {double stepM = 20}) {
    final out = <GeoPoint>[pts.first];
    for (var i = 1; i < pts.length; i++) {
      final d = distanceM(pts[i - 1], pts[i]);
      final n = math.max(1, (d / stepM).ceil());
      for (var k = 1; k <= n; k++) {
        out.add(lerpPoint(pts[i - 1], pts[i], k / n));
      }
    }
    return out;
  }

  /// The Valhalla `trip` object for this route.
  static Map<String, dynamic> valhallaTrip({
    List<(GeoPoint, int, String, int)> c = corners,
  }) {
    final shape = <GeoPoint>[c.first.$1];
    final begin = <int>[0];
    for (var i = 1; i < c.length; i++) {
      final seg = densify([c[i - 1].$1, c[i].$1]);
      shape.addAll(seg.skip(1));
      begin.add(shape.length - 1);
    }
    final maneuvers = <Map<String, dynamic>>[];
    var total = 0.0;
    for (var i = 0; i < c.length; i++) {
      final last = i == c.length - 1;
      final len = last ? 0.0 : distanceM(c[i].$1, c[i + 1].$1);
      total += len;
      maneuvers.add({
        'type': c[i].$2,
        'instruction': '',
        if (c[i].$3.isNotEmpty) 'street_names': [c[i].$3],
        'length': len / 1000,
        'time': len / speedMs,
        'begin_shape_index': begin[i],
        'end_shape_index': last ? begin[i] : begin[i + 1],
        if (c[i].$4 > 0) 'roundabout_exit_count': c[i].$4,
        // Two lanes: left one goes onto the flyover.
        if (c[i].$2 == 24)
          'lanes': [
            {'directions': 2 | 16, 'active': 16},
            {'directions': 2},
            {'directions': 2 | 64},
          ],
      });
    }
    return {
      'legs': [
        {'shape': encodePolyline(shape), 'maneuvers': maneuvers},
      ],
      'summary': {'length': total / 1000, 'time': total / speedMs},
    };
  }

  /// Fastest, Fun and Simple all return this line; Fun is a little longer
  /// on paper so the preview shows three different numbers.
  static Map<RouteStyle, PlannedRoute> routes(RouteProfile profile) => {
    for (final s in RouteStyle.values)
      s: PlannedRoute.fromValhallaTrip(
        valhallaTrip(),
        style: s,
        profile: profile,
        speedLimits: const [SpeedLimitSpan(0, 40, 40)],
      ),
  };

  static PlannedRoute route() =>
      routes(RouteProfile.motorcycle)[RouteStyle.fastest]!;

  /// GPS fixes riding the route at [speedMs], one a second, starting at
  /// [start]. With [leaveAtCorner], the rider rides straight on past that
  /// corner for [offRouteM] instead of turning.
  static List<Fix> ride({
    DateTime? start,
    int? leaveAtCorner,
    double offRouteM = 600,
    double speed = speedMs,
  }) {
    final t0 = start ?? DateTime.utc(2026, 12, 20, 6);
    final pts = <GeoPoint>[for (final c in corners) c.$1];
    List<GeoPoint> path;
    if (leaveAtCorner != null) {
      final a = pts[leaveAtCorner - 1], b = pts[leaveAtCorner];
      final past = offsetPoint(b, bearingDeg(a, b), offRouteM);
      path = [...pts.take(leaveAtCorner + 1), past];
    } else {
      path = pts;
    }
    final dense = densify(path, stepM: 1);
    final fixes = <Fix>[];
    var along = 0.0, next = 0.0;
    for (var i = 0; i < dense.length; i++) {
      if (i > 0) along += distanceM(dense[i - 1], dense[i]);
      if (along + 1e-6 < next && i != dense.length - 1) continue;
      final heading = i + 1 < dense.length
          ? bearingDeg(dense[i], dense[i + 1])
          : bearingDeg(dense[i - 1], dense[i]);
      fixes.add(
        Fix(
          point: dense[i],
          time: t0.add(Duration(milliseconds: (along / speed * 1000).round())),
          speedMs: speed,
          headingDeg: heading,
          accuracyM: 5,
        ),
      );
      next += speed;
    }
    return fixes;
  }

  /// Fixes as a GPX track for the Android emulator's location player.
  static String gpx(List<Fix> fixes, {String name = 'RideDeck fixture'}) {
    final b = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln(
        '<gpx version="1.1" creator="RideDeck tool/make_gpx.dart" '
        'xmlns="http://www.topografix.com/GPX/1/1">',
      )
      ..writeln('<trk><name>$name</name><trkseg>');
    for (final f in fixes) {
      b.writeln(
        '<trkpt lat="${f.point.lat.toStringAsFixed(6)}" '
        'lon="${f.point.lng.toStringAsFixed(6)}">'
        '<time>${f.time.toUtc().toIso8601String()}</time></trkpt>',
      );
    }
    b.writeln('</trkseg></trk></gpx>');
    return b.toString();
  }
}

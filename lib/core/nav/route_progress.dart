import 'dart:math' as math;

import '../geo.dart';
import 'route.dart';

/// Where the rider is on a planned route.
class RouteFix {
  const RouteFix({
    required this.segment,
    required this.snapped,
    required this.alongM,
    required this.offsetM,
  });

  /// Index of the shape segment (shape[segment] to shape[segment + 1]).
  final int segment;
  final GeoPoint snapped;

  /// Distance from the start of the route to [snapped].
  final double alongM;

  /// Distance from the GPS fix to the route line.
  final double offsetM;
}

/// Precomputed geometry of a route for fast snapping.
class RouteGeometry {
  RouteGeometry(this.shape) : cumulative = _cumulative(shape);

  final List<GeoPoint> shape;

  /// cumulative[i] = distance along the line to shape[i].
  final List<double> cumulative;

  double get lengthM => cumulative.isEmpty ? 0 : cumulative.last;

  static List<double> _cumulative(List<GeoPoint> s) {
    final out = List<double>.filled(s.length, 0);
    for (var i = 1; i < s.length; i++) {
      out[i] = out[i - 1] + distanceM(s[i - 1], s[i]);
    }
    return out;
  }

  /// Snaps [p] to the line. Looks near [hint] first (just behind it and well
  /// ahead), so a route that doubles back past the same spot keeps the rider
  /// on the right pass; falls back to the whole line when nothing near the
  /// hint is within [windowFallbackM].
  RouteFix snap(GeoPoint p, {int hint = 0, double windowFallbackM = 60}) {
    if (shape.length < 2) {
      return RouteFix(
        segment: 0,
        snapped: shape.isEmpty ? p : shape.first,
        alongM: 0,
        offsetM: shape.isEmpty ? 0 : distanceM(p, shape.first),
      );
    }
    final last = shape.length - 2;
    final from = math.max(0, hint - 3);
    final to = math.min(last, hint + 80);
    var best = _best(p, from, to);
    if (best.offsetM > windowFallbackM && (from > 0 || to < last)) {
      final all = _best(p, 0, last);
      if (all.offsetM < best.offsetM) best = all;
    }
    return best;
  }

  RouteFix _best(GeoPoint p, int from, int to) {
    var bestI = from;
    var bestT = 0.0;
    var bestD = double.infinity;
    for (var i = from; i <= to; i++) {
      final r = projectOnSegment(p, shape[i], shape[i + 1]);
      if (r.distM < bestD - 0.01) {
        bestD = r.distM;
        bestI = i;
        bestT = r.t;
      }
    }
    final a = shape[bestI], b = shape[bestI + 1];
    return RouteFix(
      segment: bestI,
      snapped: lerpPoint(a, b, bestT),
      alongM:
          cumulative[bestI] +
          (cumulative[bestI + 1] - cumulative[bestI]) * bestT,
      offsetM: bestD,
    );
  }

  /// Distance along the line to a shape index.
  double alongAt(int shapeIndex) =>
      cumulative[shapeIndex.clamp(0, cumulative.length - 1)];

  /// The point [alongM] metres from the start.
  GeoPoint pointAt(double alongM) {
    if (alongM <= 0) return shape.first;
    if (alongM >= lengthM) return shape.last;
    var lo = 0, hi = cumulative.length - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (cumulative[mid] <= alongM) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final seg = cumulative[hi] - cumulative[lo];
    return lerpPoint(
      shape[lo],
      shape[hi],
      seg == 0 ? 0 : (alongM - cumulative[lo]) / seg,
    );
  }
}

/// What the banner and panel show at one moment.
class NavSnapshot {
  const NavSnapshot({
    required this.fix,
    required this.next,
    required this.nextIndex,
    required this.distanceToNextM,
    required this.legStartDistanceM,
    required this.then,
    required this.thenDistanceM,
    required this.remainingM,
    required this.remainingS,
    required this.speedLimitKmh,
    required this.arrived,
  });

  final RouteFix fix;
  final Maneuver next;
  final int nextIndex;
  final double distanceToNextM;

  /// Distance between the previous maneuver and [next], for the banner's
  /// emptying bar.
  final double legStartDistanceM;

  /// The maneuver after [next], shown as "then right in 120 m" when close.
  final Maneuver? then;
  final double thenDistanceM;
  final double remainingM, remainingS;
  final int? speedLimitKmh;
  final bool arrived;

  /// 1 when the turn is far, 0 at the turn.
  double get barFraction {
    final span = math.min(legStartDistanceM, 1000.0);
    if (span <= 0) return 0;
    return (distanceToNextM / span).clamp(0.0, 1.0);
  }
}

/// Follows a rider along a [PlannedRoute] and works out the next maneuver,
/// distances and ETA. Pure Dart: no GPS, no clock.
class RouteFollower {
  RouteFollower(this.route)
    : geometry = RouteGeometry(route.shape),
      _maneuverAlong = [];

  final PlannedRoute route;
  final RouteGeometry geometry;
  final List<double> _maneuverAlong;
  int _hint = 0;
  double _maxAlong = 0;

  /// The rider is "at" a maneuver within this distance; the banner then
  /// moves on to the next one.
  static const passedToleranceM = 12.0;

  /// Show the "then" line when the following maneuver is this close after
  /// the next one.
  static const thenWithinM = 1000.0;

  List<double> get maneuverAlong {
    if (_maneuverAlong.isEmpty) {
      for (final m in route.maneuvers) {
        _maneuverAlong.add(geometry.alongAt(m.beginShapeIndex));
      }
    }
    return _maneuverAlong;
  }

  RouteFix snap(GeoPoint p) {
    final f = geometry.snap(p, hint: _hint);
    // Only follow progress forward while on the line, so GPS jitter at a
    // junction can't move the banner back to a turn already taken.
    if (f.offsetM <= 50) {
      _hint = f.segment;
      _maxAlong = math.max(_maxAlong, f.alongM);
    }
    return f;
  }

  NavSnapshot update(GeoPoint p) => snapshotFor(snap(p));

  NavSnapshot snapshotFor(RouteFix fix) {
    final along = math.max(fix.alongM, _maxAlong - 30);
    final ms = maneuverAlong;
    var i = 1;
    while (i < ms.length - 1 && ms[i] <= along + passedToleranceM) {
      i++;
    }
    if (ms.length == 1) i = 0;
    final next = route.maneuvers[i];
    final dist = math.max(0.0, ms[i] - along);
    final prevAlong = i > 0 ? ms[i - 1] : 0.0;
    Maneuver? then;
    var thenDist = 0.0;
    if (i + 1 < ms.length) {
      thenDist = ms[i + 1] - ms[i];
      if (thenDist <= thenWithinM) then = route.maneuvers[i + 1];
    }
    final remainingM = math.max(0.0, geometry.lengthM - along);
    return NavSnapshot(
      fix: fix,
      next: next,
      nextIndex: i,
      distanceToNextM: dist,
      legStartDistanceM: ms[i] - prevAlong,
      then: then,
      thenDistanceM: thenDist,
      remainingM: remainingM,
      remainingS: _remainingTime(i, dist),
      speedLimitKmh: _speedLimitAt(fix.segment),
      arrived: next.kind == TurnKind.arrive && dist <= 25,
    );
  }

  /// Time of the current stretch scaled by what's left of it, plus the
  /// time of every stretch after it.
  double _remainingTime(int nextIndex, double distToNext) {
    final ms = route.maneuvers;
    var t = 0.0;
    final cur = ms[nextIndex - (nextIndex > 0 ? 1 : 0)];
    if (nextIndex > 0 && cur.lengthM > 0) {
      t += cur.timeS * (distToNext / cur.lengthM).clamp(0.0, 1.0);
    }
    for (var k = nextIndex; k < ms.length; k++) {
      t += ms[k].timeS;
    }
    return t;
  }

  int? _speedLimitAt(int segment) {
    for (final s in route.speedLimits) {
      if (segment >= s.fromIndex && segment < s.toIndex) return s.kmh;
    }
    return null;
  }
}

import 'dart:math' as math;

import '../fix.dart';
import '../geo.dart';
import 'track.dart';

/// A place where the rider stopped (SDD, Stop detection).
class RideStop {
  RideStop({
    required this.point,
    required this.start,
    required this.end,
    this.placeName,
    this.label,
  });

  final GeoPoint point;
  final DateTime start;
  DateTime end;

  /// From reverse geocoding when online.
  String? placeName;

  /// The rider's own label ("Tea", "Fuel"), set after the ride.
  String? label;

  Duration get duration => end.difference(start);

  Map<String, dynamic> toJson() => {
    'lat': point.lat,
    'lng': point.lng,
    'start': start.toIso8601String(),
    'end': end.toIso8601String(),
    if (placeName != null) 'place': placeName,
    if (label != null) 'label': label,
  };

  factory RideStop.fromJson(Map<String, dynamic> j) => RideStop(
    point: GeoPoint.fromJson(j),
    start: DateTime.parse(j['start'] as String),
    end: DateTime.parse(j['end'] as String),
    placeName: j['place'] as String?,
    label: j['label'] as String?,
  );
}

/// Totals for one ride. Time is split into moving, traffic (signals, jams,
/// halts under 2 minutes) and stopped (detected stops).
class RideStats {
  RideStats();

  double distanceM = 0;
  double movingS = 0, trafficS = 0, stoppedS = 0;
  double maxSpeedKmh = 0;
  double elevationGainM = 0;

  double get totalS => movingS + trafficS + stoppedS;

  /// Over the whole ride, stops included.
  double get avgKmh => totalS <= 0 ? 0 : distanceM / totalS * 3.6;

  /// While moving only.
  double get movingAvgKmh => movingS <= 0 ? 0 : distanceM / movingS * 3.6;

  Map<String, dynamic> toJson() => {
    'distanceM': distanceM,
    'movingS': movingS,
    'trafficS': trafficS,
    'stoppedS': stoppedS,
    'maxSpeedKmh': maxSpeedKmh,
    'elevationGainM': elevationGainM,
  };

  factory RideStats.fromJson(Map<String, dynamic> j) {
    double n(String k) => (j[k] as num?)?.toDouble() ?? 0;
    return RideStats()
      ..distanceM = n('distanceM')
      ..movingS = n('movingS')
      ..trafficS = n('trafficS')
      ..stoppedS = n('stoppedS')
      ..maxSpeedKmh = n('maxSpeedKmh')
      ..elevationGainM = n('elevationGainM');
  }
}

class _Candidate {
  _Candidate(this.anchor, this.start);
  final GeoPoint anchor;
  final DateTime start;
  double seconds = 0;
}

/// Turns a stream of fixes into ride stats and stops. Pure Dart: the
/// recorder feeds it live, tests and replays feed it a saved track.
///
/// Stop detection (SDD defaults, tuned in field tests):
/// - a stop starts when the bike stays within [stopRadiusM] of one spot for
///   [stopAfter] after slowing under [haltKmh];
/// - it ends when the bike moves more than [leaveRadiusM] away;
/// - halts shorter than that (signals) are traffic time, and so is creeping
///   at under [creepKmh] between halts less than a minute apart (a jam);
/// - a stop within [leaveRadiusM] of the previous one merges into it.
class RideAnalyzer {
  RideAnalyzer({
    TrackFilter? filter,
    this.haltKmh = 3,
    this.creepKmh = 10,
    this.stopRadiusM = 30,
    this.leaveRadiusM = 50,
    this.stopAfter = const Duration(minutes: 2),
    this.minMoveMs = 0.8,
  }) : filter = filter ?? TrackFilter();

  final TrackFilter filter;
  final double haltKmh, creepKmh, stopRadiusM, leaveRadiusM, minMoveMs;
  final Duration stopAfter;

  final RideStats stats = RideStats();
  final List<RideStop> stops = [];

  /// Called when a stop is confirmed (for reverse geocoding).
  void Function(RideStop stop)? onStop;

  Fix? _prev;
  _Candidate? _cand;
  RideStop? _open;
  DateTime? _lastHaltEnd;
  double _pendingCreepS = 0;
  final List<double> _speeds = [];
  final List<Fix> _recent = [];
  GeoPoint? _anchor;
  DateTime? _anchorAt;
  bool _anchorMoving = false;
  double? _altRef;

  /// The stop the rider is in right now, if any.
  RideStop? get currentStop => _open;

  /// Seconds of riding since the last stop ended (or since the start), for
  /// break reminders.
  double ridingSinceStopS = 0;

  /// Start a new segment: the next fix is not joined to the last (resume
  /// after pause).
  void breakSegment() {
    filter.breakSegment();
    _closeCandidate(asTraffic: true);
    _open = null;
  }

  /// Feeds one fix. Returns what the filter made of it, so the recorder
  /// knows whether to store the point and whether it starts a segment.
  FixVerdict add(Fix f) {
    final v = filter.add(f);
    if (v == FixVerdict.drop) return v;
    _altitude(f);
    final prev = _prev;
    _prev = f;
    if (v == FixVerdict.gap || prev == null) {
      _recent
        ..clear()
        ..add(f);
      _anchor = f.point;
      _anchorAt = f.time;
      _anchorMoving = false;
      return v;
    }

    final dt = f.time.difference(prev.time).inMilliseconds / 1000;
    final d = distanceM(prev.point, f.point);
    final lost = dt > filter.lostAfter.inSeconds;
    _recent.add(f);
    if (_recent.length > 6) _recent.removeAt(0);
    var speed = f.speedMs;
    if (speed <= 0) {
      // Some receivers (and emulator GPS) report no speed: use the
      // displacement over the last ~5 s, which averages out the scatter.
      final first = _recent.first;
      final span = f.time.difference(first.time).inMilliseconds / 1000;
      if (span > 0) speed = distanceM(first.point, f.point) / span;
    }
    if (lost) speed = d / dt;
    // Reported speed only: the window estimate above is too noisy to
    // decide on its own (the chord's own pace covers receivers without it).
    _distance(
      f,
      moving: f.speedMs >= minMoveMs || prev.speedMs >= minMoveMs,
      lost: lost,
    );
    _maxSpeed(f);
    _classify(f, dt, speed * 3.6);
    return v;
  }

  void _classify(Fix f, double dt, double kmh) {
    final open = _open;
    if (open != null) {
      if (distanceM(open.point, f.point) <= leaveRadiusM) {
        stats.stoppedS += dt;
        open.end = f.time;
        return;
      }
      _open = null;
      _lastHaltEnd = null;
      ridingSinceStopS = 0;
    }
    final cand = _cand;
    if (cand != null) {
      if (distanceM(cand.anchor, f.point) <= stopRadiusM) {
        cand.seconds += dt;
        if (f.time.difference(cand.start) >= stopAfter) _confirm(cand, f);
        return;
      }
      _closeCandidate(asTraffic: true, at: f.time);
    }
    if (kmh < haltKmh) {
      stats.trafficS += _pendingCreepS;
      _pendingCreepS = 0;
      _cand = _Candidate(f.point, f.time.subtract(_ms(dt)))..seconds = dt;
      return;
    }
    ridingSinceStopS += dt;
    final recentHalt =
        _lastHaltEnd != null &&
        f.time.difference(_lastHaltEnd!) <= const Duration(seconds: 60);
    if (kmh < creepKmh && recentHalt) {
      _pendingCreepS += dt;
    } else {
      stats.movingS += _pendingCreepS + dt;
      _pendingCreepS = 0;
      if (kmh >= creepKmh) _lastHaltEnd = null;
    }
  }

  static Duration _ms(double s) => Duration(milliseconds: (s * 1000).round());

  void _confirm(_Candidate cand, Fix f) {
    _cand = null;
    stats.stoppedS += cand.seconds;
    final last = stops.isEmpty ? null : stops.last;
    if (last != null && distanceM(last.point, cand.anchor) <= leaveRadiusM) {
      // Merge: the bike was only moved a few metres.
      last.end = f.time;
      _open = last;
      return;
    }
    final stop = RideStop(point: cand.anchor, start: cand.start, end: f.time);
    stops.add(stop);
    _open = stop;
    onStop?.call(stop);
  }

  void _closeCandidate({required bool asTraffic, DateTime? at}) {
    final c = _cand;
    if (c == null) return;
    _cand = null;
    if (asTraffic) stats.trafficS += c.seconds;
    _lastHaltEnd = at;
  }

  /// Distance is measured between points at least [chordM] apart, so GPS
  /// scatter around the true line doesn't add up into extra kilometres
  /// (the along-track part of the noise cancels out).
  static const chordM = 25.0;

  void _distance(Fix f, {required bool moving, required bool lost}) {
    final a = _anchor;
    if (a == null) {
      _anchor = f.point;
      _anchorAt = f.time;
      return;
    }
    _anchorMoving |= moving;
    final d = distanceM(a, f.point);
    if (lost || d >= math.max(chordM, 2 * f.accuracyM)) {
      final secs = f.time.difference(_anchorAt ?? f.time).inMilliseconds / 1000;
      // A chord crossed at walking pace or faster is real movement even if
      // the receiver reported no speed; slow drift while parked is not.
      final brisk = secs > 0 && d / secs >= minMoveMs;
      if (_anchorMoving || lost || brisk) stats.distanceM += d;
      _anchor = f.point;
      _anchorAt = f.time;
      _anchorMoving = false;
    }
  }

  void _maxSpeed(Fix f) {
    if (f.accuracyM > 25) return;
    _speeds.add(f.speedKmh);
    if (_speeds.length > 3) _speeds.removeAt(0);
    if (_speeds.length < 3) return;
    // Median of three ignores a single spike.
    final s = [..._speeds]..sort();
    if (s[1] > stats.maxSpeedKmh) stats.maxSpeedKmh = s[1];
  }

  void _altitude(Fix f) {
    final a = f.altitudeM;
    if (a == null || f.accuracyM > 25) return;
    final ref = _altRef;
    if (ref == null) {
      _altRef = a;
    } else if (a > ref + 5) {
      // GPS height is noisy: count only climbs beyond 5 m.
      stats.elevationGainM += a - ref;
      _altRef = a;
    } else if (a < ref - 5) {
      _altRef = a;
    }
  }

  /// End of the ride: leftover halt and creep time counts as traffic.
  void finish() {
    final a = _anchor, p = _prev;
    if (a != null && p != null && _anchorMoving) {
      stats.distanceM += distanceM(a, p.point);
    }
    _anchor = p?.point;
    _anchorAt = p?.time;
    _anchorMoving = false;
    _closeCandidate(asTraffic: true);
    stats.trafficS += _pendingCreepS;
    _pendingCreepS = 0;
    _open = null;
  }

  /// Recomputes stats and stops from a saved track.
  static RideAnalyzer replay(Iterable<TrackPoint> points) {
    final a = RideAnalyzer();
    for (final p in points) {
      if (p.gapBefore) a.breakSegment();
      a.add(p.toFix());
    }
    a.finish();
    return a;
  }
}

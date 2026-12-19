import '../fix.dart';
import '../geo.dart';

/// One stored point of a ride's track.
class TrackPoint {
  const TrackPoint({
    required this.time,
    required this.point,
    this.speedMs = 0,
    this.accuracyM = 0,
    this.altitudeM,
    this.gapBefore = false,
  });

  final DateTime time;
  final GeoPoint point;
  final double speedMs, accuracyM;
  final double? altitudeM;

  /// No line joins this point to the one before (GPS lost too long, or the
  /// ride was paused).
  final bool gapBefore;

  factory TrackPoint.fromFix(Fix f, {bool gapBefore = false}) => TrackPoint(
    time: f.time,
    point: f.point,
    speedMs: f.speedMs,
    accuracyM: f.accuracyM,
    altitudeM: f.altitudeM,
    gapBefore: gapBefore,
  );

  Fix toFix() => Fix(
    point: point,
    time: time,
    speedMs: speedMs,
    accuracyM: accuracyM,
    altitudeM: altitudeM,
  );
}

/// What the track filter decided about one fix.
enum FixVerdict {
  /// Joined to the previous point with a line.
  join,

  /// Kept, but starts a new segment (no line, no distance across the gap).
  gap,

  /// Dropped (inaccurate, or a jump no bike can make).
  drop,
}

/// Cleans the raw GPS stream for recording (SDD, Corner cases):
/// - drops fixes with accuracy worse than 50 m;
/// - drops jumps that imply more than 200 km/h (city reflections);
/// - after the GPS was lost (tunnel, ghat), joins the gap with a straight
///   line only if the implied speed is believable (under 150 km/h),
///   otherwise leaves it as a gap.
class TrackFilter {
  TrackFilter({
    this.maxAccuracyM = 50,
    this.maxJumpKmh = 200,
    this.maxGapKmh = 150,
    this.lostAfter = const Duration(seconds: 10),
  });

  final double maxAccuracyM, maxJumpKmh, maxGapKmh;

  /// A longer silence than this counts as "GPS lost".
  final Duration lostAfter;

  Fix? _last;
  int _dropsInARow = 0;
  bool _forceGap = true;

  Fix? get last => _last;

  /// The next accepted fix starts a new segment (after a pause).
  void breakSegment() => _forceGap = true;

  FixVerdict add(Fix f) {
    if (f.accuracyM > maxAccuracyM) return FixVerdict.drop;
    final prev = _last;
    if (prev == null || _forceGap) {
      _accept(f);
      _forceGap = false;
      return FixVerdict.gap;
    }
    final dt = f.time.difference(prev.time).inMilliseconds / 1000;
    if (dt <= 0) return FixVerdict.drop;
    final d = distanceM(prev.point, f.point);
    final kmh = d / dt * 3.6;
    if (dt > lostAfter.inSeconds) {
      _accept(f);
      return kmh <= maxGapKmh ? FixVerdict.join : FixVerdict.gap;
    }
    if (kmh > maxJumpKmh) {
      // If the last kept point was itself the bad one, the stream never
      // agrees with it again: give up on it after a few fixes.
      if (++_dropsInARow >= 5) {
        _accept(f);
        return FixVerdict.gap;
      }
      return FixVerdict.drop;
    }
    _accept(f);
    return FixVerdict.join;
  }

  void _accept(Fix f) {
    _last = f;
    _dropsInARow = 0;
  }
}

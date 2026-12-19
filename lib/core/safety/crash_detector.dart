import 'dart:math' as math;

enum CrashPhase { idle, impact, stillCheck, crash }

/// Crash detection (SDD, Key algorithms > Crash detection). Pure Dart: the
/// safety controller feeds accelerometer samples (with gravity, m/s²) and
/// GPS speeds. Thresholds are the SDD's starting values, tuned in field
/// tests (testing layer 7). Best-effort by design.
class CrashDetector {
  CrashDetector({
    this.armKmh = 15,
    this.armFor = const Duration(seconds: 10),
    this.impactG = 4,
    this.impactFor = const Duration(milliseconds: 50),
    this.stopKmh = 5,
    this.stopWithin = const Duration(seconds: 5),
    this.stillFor = const Duration(seconds: 10),
    this.stillStdG = 0.35,
    this.tiltDeg = 60,
    this.rideOnKmh = 10,
  });

  final double armKmh, impactG, stopKmh, stillStdG, tiltDeg, rideOnKmh;
  final Duration armFor, impactFor, stopWithin, stillFor;

  static const g0 = 9.80665;

  CrashPhase phase = CrashPhase.idle;

  /// When the countdown should start (phase becomes [CrashPhase.crash]).
  DateTime? crashAt;

  /// The most recent impact, for the log.
  DateTime? impactAt;
  double peakG = 0;

  DateTime? _fastSince, _overSince, _stoppedAt;
  double _lastKmh = 0;
  bool recording = false;

  // Gravity direction before the impact (slow average while riding).
  List<double>? _gravity;
  List<double>? _gravityAtImpact;
  final List<double> _stillMags = [];
  final List<double> _post = [0, 0, 0];
  int _postN = 0;

  /// Armed: a ride is recording and GPS speed has been above 15 km/h for
  /// the last 10 seconds.
  bool armedAt(DateTime t) =>
      recording &&
      _fastSince != null &&
      _lastKmh > armKmh &&
      t.difference(_fastSince!) >= armFor;

  void reset() {
    phase = CrashPhase.idle;
    crashAt = null;
    _overSince = null;
    _stoppedAt = null;
    _stillMags.clear();
    _post.fillRange(0, 3, 0);
    _postN = 0;
    peakG = 0;
  }

  void onSpeed(DateTime t, double kmh) {
    _lastKmh = kmh;
    if (kmh > armKmh) {
      _fastSince ??= t;
    } else {
      _fastSince = null;
    }
    switch (phase) {
      case CrashPhase.impact:
        if (kmh < stopKmh) {
          phase = CrashPhase.stillCheck;
          _stoppedAt = t;
          _stillMags.clear();
          _post.fillRange(0, 3, 0);
          _postN = 0;
        } else if (t.difference(impactAt!) > stopWithin) {
          reset(); // a bump at speed: the bike didn't stop
        }
      case CrashPhase.stillCheck:
        if (kmh > rideOnKmh) reset(); // braked hard and rode on
      default:
        break;
    }
  }

  /// One accelerometer sample. Returns true when a crash is confirmed.
  bool onAccel(DateTime t, double x, double y, double z) {
    final mag = math.sqrt(x * x + y * y + z * z) / g0;
    switch (phase) {
      case CrashPhase.idle:
        if (mag < 1.5) {
          // Slow gravity estimate while riding normally.
          final gv = _gravity ??= [x, y, z];
          gv[0] += (x - gv[0]) * 0.02;
          gv[1] += (y - gv[1]) * 0.02;
          gv[2] += (z - gv[2]) * 0.02;
        }
        if (mag >= impactG) {
          _overSince ??= t;
          if (t.difference(_overSince!) >= impactFor && armedAt(_overSince!)) {
            phase = CrashPhase.impact;
            impactAt = _overSince;
            peakG = mag;
            _gravityAtImpact = _gravity == null ? null : List.of(_gravity!);
          }
        } else {
          _overSince = null;
        }
      case CrashPhase.impact:
        peakG = math.max(peakG, mag);
        if (t.difference(impactAt!) > stopWithin) reset();
      case CrashPhase.stillCheck:
        _stillMags.add(mag);
        _post[0] += x;
        _post[1] += y;
        _post[2] += z;
        _postN++;
        if (t.difference(_stoppedAt!) >= stillFor) {
          if (_still() || _tilted()) {
            phase = CrashPhase.crash;
            crashAt = t;
            return true;
          }
          reset(); // the rider picked the phone up and is moving it
        }
      case CrashPhase.crash:
        break;
    }
    return false;
  }

  bool _still() {
    if (_stillMags.length < 10) return false;
    final mean = _stillMags.reduce((a, b) => a + b) / _stillMags.length;
    var v = 0.0;
    for (final m in _stillMags) {
      v += (m - mean) * (m - mean);
    }
    return math.sqrt(v / _stillMags.length) < stillStdG;
  }

  /// The phone ended up on its side or upside down compared with riding.
  bool _tilted() {
    final a = _gravityAtImpact;
    if (a == null || _postN == 0) return false;
    final b = [_post[0] / _postN, _post[1] / _postN, _post[2] / _postN];
    final la = math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2]);
    final lb = math.sqrt(b[0] * b[0] + b[1] * b[1] + b[2] * b[2]);
    if (la < 1 || lb < 1) return false;
    final cos = (a[0] * b[0] + a[1] * b[1] + a[2] * b[2]) / (la * lb);
    return math.acos(cos.clamp(-1.0, 1.0)) * 180 / math.pi >= tiltDeg;
  }
}

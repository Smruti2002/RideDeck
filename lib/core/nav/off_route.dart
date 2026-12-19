/// Off-route rule from the SDD: more than [thresholdM] from the line for
/// [holdFor]; then ask "New route?" (or reroute automatically), fetching at
/// most once every [minRerouteGap].
class OffRouteDetector {
  OffRouteDetector({
    this.thresholdM = 50,
    this.holdFor = const Duration(seconds: 10),
    this.minRerouteGap = const Duration(seconds: 30),
    this.maxAccuracyM = 50,
  });

  final double thresholdM;
  final Duration holdFor;
  final Duration minRerouteGap;

  /// Fixes worse than this are ignored, so a bad fix in a city canyon
  /// can't start or end an off-route episode.
  final double maxAccuracyM;

  DateTime? _awaySince;
  DateTime? _lastReroute;
  bool _offRoute = false;
  bool _dismissed = false;

  bool get offRoute => _offRoute;

  /// When the rider left the line, while they are away from it.
  DateTime? get awaySince => _awaySince;

  /// Feeds one fix. Returns true on the fix that makes the rider off route.
  bool addFix({
    required double offsetM,
    required DateTime at,
    double accuracyM = 0,
  }) {
    if (accuracyM > maxAccuracyM) return false;
    if (offsetM <= thresholdM) {
      _awaySince = null;
      _offRoute = false;
      _dismissed = false;
      return false;
    }
    _awaySince ??= at;
    if (!_offRoute && !_dismissed && at.difference(_awaySince!) >= holdFor) {
      _offRoute = true;
      return true;
    }
    return false;
  }

  /// Whether a new route may be fetched now.
  bool canReroute(DateTime at) =>
      _lastReroute == null || at.difference(_lastReroute!) >= minRerouteGap;

  /// Time until [canReroute] turns true.
  Duration waitBeforeReroute(DateTime at) {
    if (canReroute(at)) return Duration.zero;
    return minRerouteGap - at.difference(_lastReroute!);
  }

  void markRerouted(DateTime at) => _lastReroute = at;

  /// The rider chose "Keep my way": stay quiet until they come back to the
  /// line and leave it again.
  void dismiss() {
    _offRoute = false;
    _dismissed = true;
  }

  /// A new route replaced the old one.
  void reset() {
    _awaySince = null;
    _offRoute = false;
    _dismissed = false;
  }
}

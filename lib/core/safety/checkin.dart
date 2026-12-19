import '../geo.dart';

enum CheckInStatus { running, asking, alerted, safe, cancelled }

/// Home-safe check-in timer (SDD, Key algorithms):
/// - deadline = start + route ETA + buffer (30 min by default);
/// - long stops push it back by their length;
/// - ending within 300 m of the destination, or "I'm safe", stops it;
/// - at the deadline the app asks "Are you OK?" for 2 minutes, then texts.
class CheckIn {
  CheckIn({
    required this.destinationName,
    required this.destination,
    required DateTime start,
    required double etaS,
    this.buffer = const Duration(minutes: 30),
    this.askFor = const Duration(minutes: 2),
  }) : deadline = start.add(Duration(seconds: etaS.round())).add(buffer);

  final String destinationName;
  final GeoPoint destination;
  final Duration buffer, askFor;
  DateTime deadline;
  CheckInStatus status = CheckInStatus.running;
  DateTime? askingSince, alertedAt;

  static const safeRadiusM = 300.0;

  bool get active =>
      status == CheckInStatus.running || status == CheckInStatus.asking;

  /// A stop pushes the deadline back by its length.
  void pushBack(Duration d) {
    if (status == CheckInStatus.running) deadline = deadline.add(d);
  }

  void extend(Duration d, DateTime now) {
    if (!active) return;
    final base = deadline.isAfter(now) ? deadline : now;
    deadline = base.add(d);
    status = CheckInStatus.running;
    askingSince = null;
  }

  void imSafe() {
    if (active) status = CheckInStatus.safe;
  }

  /// The ride ended at [at]. Safe if near the destination; otherwise the
  /// timer keeps running (the rider decides in the app).
  bool endRideAt(GeoPoint? at) {
    if (at != null && distanceM(at, destination) <= safeRadiusM) {
      imSafe();
      return true;
    }
    return false;
  }

  /// Advances the timer. Returns what the app should do now.
  CheckInAction tick(DateTime now) {
    switch (status) {
      case CheckInStatus.running:
        if (!now.isBefore(deadline)) {
          status = CheckInStatus.asking;
          askingSince = now;
          return CheckInAction.ask;
        }
      case CheckInStatus.asking:
        if (now.difference(askingSince!) >= askFor) {
          status = CheckInStatus.alerted;
          alertedAt = now;
          return CheckInAction.text;
        }
      default:
        break;
    }
    return CheckInAction.none;
  }

  Map<String, dynamic> toJson() => {
    'destinationName': destinationName,
    'destination': destination.toJson(),
    'deadline': deadline.toIso8601String(),
    'status': status.name,
    'bufferS': buffer.inSeconds,
    if (askingSince != null) 'askingSince': askingSince!.toIso8601String(),
  };

  factory CheckIn.fromJson(Map<String, dynamic> j) {
    final c = CheckIn(
      destinationName: j['destinationName'] as String? ?? '',
      destination: GeoPoint.fromJson(
        (j['destination'] as Map).cast<String, dynamic>(),
      ),
      start: DateTime.parse(j['deadline'] as String),
      etaS: 0,
      buffer: Duration.zero,
    );
    c.status =
        CheckInStatus.values.asNameMap()[j['status']] ?? CheckInStatus.running;
    if (j['askingSince'] != null) {
      c.askingSince = DateTime.parse(j['askingSince'] as String);
    }
    return c;
  }
}

enum CheckInAction { none, ask, text }

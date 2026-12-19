import '../geo.dart';
import '../sun.dart';

/// Destination mode (SDD, Ride capture): arrival time against the next
/// sunrise or sunset at the destination.
class DestinationInfo {
  const DestinationInfo({
    required this.arrive,
    required this.sunEvent,
    required this.sunAt,
  });

  final DateTime arrive;

  /// "sunset" or "sunrise", whichever comes next, or null near the poles.
  final String? sunEvent;
  final DateTime? sunAt;

  /// Time from now until the sun event.
  Duration? until(DateTime now) => sunAt?.difference(now);

  /// Positive: arriving this long before the sun event.
  Duration? get margin => sunAt?.difference(arrive);

  /// For the chip: "Sunset 18:05 · arrive 20 min before".
  String describe(DateTime now, String Function(DateTime) hhmm) {
    final at = sunAt, m = margin;
    if (at == null || m == null || sunEvent == null) {
      return 'Arrive ${hhmm(arrive)}';
    }
    final name = sunEvent == 'sunset' ? 'Sunset' : 'Sunrise';
    final mins = m.inMinutes.abs();
    final span = mins >= 60 ? '${mins ~/ 60} h ${mins % 60} min' : '$mins min';
    final rel = m.isNegative ? 'after' : 'before';
    return '$name ${hhmm(at.toLocal())} · arrive $span $rel';
  }

  static DestinationInfo compute({
    required DateTime now,
    required double remainingS,
    required GeoPoint destination,
  }) {
    final arrive = now.add(Duration(seconds: remainingS.round()));
    DateTime? sunAt;
    String? event;
    // Look at today and tomorrow for the first event after now.
    for (var d = 0; d < 2 && sunAt == null; d++) {
      final day = now.toUtc().add(Duration(days: d));
      final t = sunTimes(day, destination.lat, destination.lng);
      final candidates = [
        if (t.sunrise != null) ('sunrise', t.sunrise!),
        if (t.sunset != null) ('sunset', t.sunset!),
      ]..sort((a, b) => a.$2.compareTo(b.$2));
      for (final (name, at) in candidates) {
        if (at.isAfter(now.toUtc())) {
          sunAt = at;
          event = name;
          break;
        }
      }
    }
    return DestinationInfo(arrive: arrive, sunEvent: event, sunAt: sunAt);
  }
}

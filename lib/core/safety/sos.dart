import '../geo.dart';

/// Map link anyone can open from an SMS.
String mapLink(GeoPoint p) =>
    'https://maps.google.com/?q=${p.lat.toStringAsFixed(5)},${p.lng.toStringAsFixed(5)}';

String _hhmm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// The texts the safety kit sends (SDD, Solo safety kit). Short enough for
/// one or two SMS parts.
class SosText {
  static String crash(String rider, GeoPoint? at, DateTime when) =>
      'RideDeck: $rider may have crashed and did not answer the alarm. '
      'Location${at == null ? ' unknown' : ': ${mapLink(at)}'} at ${_hhmm(when)}. '
      'Please call them.';

  static String manual(String rider, GeoPoint? at, DateTime when) =>
      'RideDeck SOS from $rider. '
      'Location${at == null ? ' unknown' : ': ${mapLink(at)}'} at ${_hhmm(when)}. '
      'Please call them.';

  static String update(String rider, GeoPoint? at, DateTime when) =>
      'RideDeck: $rider\'s location at ${_hhmm(when)}'
      '${at == null ? ' is unknown' : ': ${mapLink(at)}'}.';

  static String ok(String rider, DateTime when) =>
      'RideDeck: $rider says they are OK (${_hhmm(when)}). '
      'Sorry for the alarm.';

  static String checkIn(
    String rider,
    String destination,
    GeoPoint? last,
    DateTime lastAt,
  ) =>
      'RideDeck: $rider hasn\'t checked in from their ride to $destination. '
      'Last location: ${last == null ? 'unknown' : mapLink(last)}, ${_hhmm(lastAt)}.';

  static String reached(String rider, String destination, DateTime when) =>
      'RideDeck: $rider reached $destination safely at ${_hhmm(when)}.';
}

/// When SOS texts go out: one burst, then a location update every 5 minutes
/// for 30 minutes. A new burst is allowed only 10 minutes after the last one
/// (SDD, Security risk 20).
class SosSchedule {
  SosSchedule({
    this.every = const Duration(minutes: 5),
    this.repeatFor = const Duration(minutes: 30),
    this.burstGap = const Duration(minutes: 10),
  });

  final Duration every, repeatFor, burstGap;
  DateTime? burstAt, lastSentAt;
  bool active = false;

  bool canBurst(DateTime now) =>
      burstAt == null || now.difference(burstAt!) >= burstGap;

  /// Starts a burst if allowed. Returns false when rate-limited.
  bool start(DateTime now) {
    if (!canBurst(now)) return false;
    burstAt = lastSentAt = now;
    active = true;
    return true;
  }

  /// True when an update text is due now.
  bool updateDue(DateTime now) {
    if (!active || burstAt == null) return false;
    if (now.difference(burstAt!) > repeatFor) {
      active = false;
      return false;
    }
    if (now.difference(lastSentAt!) >= every) {
      lastSentAt = now;
      return true;
    }
    return false;
  }

  void stop() => active = false;
}

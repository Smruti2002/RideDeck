import 'dart:math' as math;

/// Sunrise and sunset (UTC) for a day and place, using NOAA's simplified
/// solar position equations. Accurate to a minute or two, which is enough to
/// switch the map to its night style.
({DateTime? sunrise, DateTime? sunset}) sunTimes(
  DateTime dayUtc,
  double lat,
  double lng,
) {
  double rad(double d) => d * math.pi / 180;
  double deg(double r) => r * 180 / math.pi;
  final day = DateTime.utc(dayUtc.year, dayUtc.month, dayUtc.day);
  // Days since J2000 (noon, 1 Jan 2000), rounded up as NOAA does.
  final n =
      (day.difference(DateTime.utc(2000, 1, 1, 12)).inMinutes / 1440 + 0.0008)
          .ceilToDouble();
  final jStar = n - lng / 360;
  final m = (357.5291 + 0.98560028 * jStar) % 360;
  final c =
      1.9148 * math.sin(rad(m)) +
      0.02 * math.sin(rad(2 * m)) +
      0.0003 * math.sin(rad(3 * m));
  final lambda = (m + c + 180 + 102.9372) % 360;
  final jTransit =
      jStar + 0.0053 * math.sin(rad(m)) - 0.0069 * math.sin(rad(2 * lambda));
  final sinDec = math.sin(rad(lambda)) * math.sin(rad(23.4397));
  final cosDec = math.cos(math.asin(sinDec));
  final cosH =
      (math.sin(rad(-0.833)) - math.sin(rad(lat)) * sinDec) /
      (math.cos(rad(lat)) * cosDec);
  if (cosH > 1 || cosH < -1) return (sunrise: null, sunset: null);
  final h = deg(math.acos(cosH));
  DateTime at(double j) => DateTime.utc(
    2000,
    1,
    1,
    12,
  ).add(Duration(milliseconds: (j * 86400000).round()));
  return (sunrise: at(jTransit - h / 360), sunset: at(jTransit + h / 360));
}

/// True between sunset and sunrise at that place.
bool isDark(DateTime now, double lat, double lng) {
  final utc = now.toUtc();
  final t = sunTimes(utc, lat, lng);
  if (t.sunrise == null || t.sunset == null) {
    // Polar day or night: decide by season.
    final summer = (utc.month >= 4 && utc.month <= 9) == (lat >= 0);
    return !summer;
  }
  return utc.isBefore(t.sunrise!) || utc.isAfter(t.sunset!);
}

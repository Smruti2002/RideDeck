import 'dart:math' as math;

import '../geo.dart';

/// Map zoom for riding: closer in town, further out on highways, and a
/// little closer just before a turn (SDD, Riding screen).
double followZoom(double speedKmh, {double? distanceToTurnM}) {
  double z;
  if (speedKmh < 20) {
    z = 17;
  } else if (speedKmh < 40) {
    z = 16.5;
  } else if (speedKmh < 60) {
    z = 16;
  } else if (speedKmh < 80) {
    z = 15.5;
  } else {
    z = 15;
  }
  if (distanceToTurnM != null && distanceToTurnM < 250) {
    z = math.min(17.5, z + 0.75);
  }
  return z;
}

/// Metres per screen point at [zoom] and [lat] (512-point tiles, MapLibre).
double metersPerPoint(double zoom, double lat) =>
    40075016.686 * math.cos(lat * math.pi / 180) / (512 * math.pow(2, zoom));

/// Camera target that puts the bike [fromBottom] of the way up a view of
/// [viewHeight] points, looking along [heading]: the target is that far
/// ahead of the bike.
GeoPoint followTarget(
  GeoPoint bike,
  double heading,
  double zoom,
  double viewHeight, {
  double fromBottom = 0.25,
}) {
  final ahead =
      (0.5 - fromBottom) * viewHeight * metersPerPoint(zoom, bike.lat);
  return offsetPoint(bike, heading, ahead);
}

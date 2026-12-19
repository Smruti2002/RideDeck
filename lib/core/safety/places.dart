import '../geo.dart';
import '../nav/route_progress.dart';

enum CorridorKind { fuel, services, food, toilets, hospital, police, mechanic }

/// A place along a planned route, from OpenStreetMap, saved in the trip pack
/// so it works offline (SDD, Offline trip pack step 4).
class CorridorPlace {
  CorridorPlace({
    required this.id,
    required this.kind,
    required this.name,
    required this.point,
    this.tags = const {},
    this.areaM2,
    this.alongM = 0,
    this.offsetM = 0,
  });

  final String id;
  final CorridorKind kind;
  final String name;
  final GeoPoint point;
  final Map<String, String> tags;
  final double? areaM2;

  /// Where it sits along the route, and how far off the line.
  double alongM, offsetM;

  String get displayName => name.isNotEmpty
      ? name
      : switch (kind) {
          CorridorKind.fuel => 'Fuel pump',
          CorridorKind.services => 'Service area',
          CorridorKind.food => 'Restaurant',
          CorridorKind.toilets => 'Public toilet',
          CorridorKind.hospital => 'Hospital',
          CorridorKind.police => 'Police station',
          CorridorKind.mechanic => 'Mechanic',
        };

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'name': name,
    'lat': point.lat,
    'lng': point.lng,
    if (tags.isNotEmpty) 'tags': tags,
    if (areaM2 != null) 'areaM2': areaM2,
    'alongM': alongM,
    'offsetM': offsetM,
  };

  /// Also reads the proxy's `/corridor` answer.
  static CorridorPlace? fromJson(Map<String, dynamic> j) {
    final kind = CorridorKind.values.asNameMap()[j['kind']];
    if (kind == null) return null;
    return CorridorPlace(
      id: j['id'] as String? ?? '',
      kind: kind,
      name: j['name'] as String? ?? '',
      point: GeoPoint.fromJson(j),
      tags: ((j['tags'] as Map?) ?? const {}).map(
        (k, v) => MapEntry(k as String, v.toString()),
      ),
      areaM2: (j['areaM2'] as num?)?.toDouble(),
      alongM: (j['alongM'] as num?)?.toDouble() ?? 0,
      offsetM: (j['offsetM'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// Places within [maxOffsetM] of the route, each placed along it, sorted by
/// distance along the route.
List<CorridorPlace> placeAlong(
  List<CorridorPlace> places,
  RouteGeometry route, {
  double maxOffsetM = 2000,
}) {
  final out = <CorridorPlace>[];
  for (final p in places) {
    final s = route.snap(p.point, windowFallbackM: 0);
    if (s.offsetM > maxOffsetM) continue;
    p
      ..alongM = s.alongM
      ..offsetM = s.offsetM;
    out.add(p);
  }
  out.sort((a, b) => a.alongM.compareTo(b.alongM));
  return out;
}

/// The nearest place of [kind] to [p] in a straight line (emergency screen).
CorridorPlace? nearestOf(
  Iterable<CorridorPlace> places,
  CorridorKind kind,
  GeoPoint p,
) {
  CorridorPlace? best;
  var bestD = double.infinity;
  for (final x in places) {
    if (x.kind != kind) continue;
    final d = distanceM(p, x.point);
    if (d < bestD) {
      bestD = d;
      best = x;
    }
  }
  return best;
}

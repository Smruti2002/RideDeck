import 'dart:convert';

import '../geo.dart';
import 'polyline.dart';

/// Route styles from the SDD: each is the same Valhalla call with different
/// costing options (see the proxy).
enum RouteStyle {
  fastest('Fastest'),
  fun('Fun'),
  simple('Simple');

  const RouteStyle(this.label);
  final String label;
}

/// Valhalla costing to ask for.
enum RouteProfile { motorcycle, motorScooter, auto }

/// What the rider does at a maneuver, independent of the routing provider.
enum TurnKind {
  depart,
  straight,
  slightLeft,
  left,
  sharpLeft,
  slightRight,
  right,
  sharpRight,
  uTurnLeft,
  uTurnRight,
  keepLeft,
  keepRight,
  rampLeft,
  rampRight,
  exitLeft,
  exitRight,
  mergeLeft,
  mergeRight,
  merge,
  roundabout,
  roundaboutExit,
  ferry,
  arrive,
}

/// Valhalla maneuver `type` (see its route API reference) to [TurnKind].
TurnKind turnKindFromValhalla(int type) => switch (type) {
  1 || 2 || 3 => TurnKind.depart,
  4 || 5 || 6 => TurnKind.arrive,
  7 || 8 || 17 || 22 => TurnKind.straight,
  9 => TurnKind.slightRight,
  10 => TurnKind.right,
  11 => TurnKind.sharpRight,
  12 => TurnKind.uTurnRight,
  13 => TurnKind.uTurnLeft,
  14 => TurnKind.sharpLeft,
  15 => TurnKind.left,
  16 => TurnKind.slightLeft,
  18 => TurnKind.rampRight,
  19 => TurnKind.rampLeft,
  20 => TurnKind.exitRight,
  21 => TurnKind.exitLeft,
  23 => TurnKind.keepRight,
  24 => TurnKind.keepLeft,
  25 => TurnKind.merge,
  26 => TurnKind.roundabout,
  27 => TurnKind.roundaboutExit,
  28 || 29 => TurnKind.ferry,
  37 => TurnKind.mergeRight,
  38 => TurnKind.mergeLeft,
  _ => TurnKind.straight,
};

/// One lane at a maneuver, from Valhalla's `lanes` bitmasks.
class Lane {
  const Lane({required this.directions, this.valid = 0, this.active = 0});
  final int directions, valid, active;

  static const through = 2,
      sharpLeft = 4,
      left = 8,
      slightLeft = 16,
      slightRight = 32,
      right = 64,
      sharpRight = 128,
      reverse = 256;

  /// The best lane for this maneuver, or a usable one if none is marked best.
  bool get recommended => active != 0 || (valid != 0);

  Map<String, int> toJson() => {
    'directions': directions,
    if (valid != 0) 'valid': valid,
    if (active != 0) 'active': active,
  };
  factory Lane.fromJson(Map<String, dynamic> j) => Lane(
    directions: (j['directions'] as num?)?.toInt() ?? 0,
    valid: (j['valid'] as num?)?.toInt() ?? 0,
    active: (j['active'] as num?)?.toInt() ?? 0,
  );
}

class Maneuver {
  const Maneuver({
    required this.kind,
    required this.instruction,
    required this.street,
    required this.lengthM,
    required this.timeS,
    required this.beginShapeIndex,
    required this.endShapeIndex,
    this.roundaboutExit = 0,
    this.lanes = const [],
    this.valhallaType = 0,
  });

  final TurnKind kind;

  /// Provider's own text, used only as a fallback.
  final String instruction;

  /// Road the maneuver turns onto (first street name), or empty.
  final String street;

  /// Length and time of the road *after* this maneuver, up to the next one.
  final double lengthM, timeS;
  final int beginShapeIndex, endShapeIndex;
  final int roundaboutExit;
  final List<Lane> lanes;
  final int valhallaType;

  factory Maneuver.fromValhalla(Map<String, dynamic> m) {
    final type = (m['type'] as num?)?.toInt() ?? 0;
    final names = (m['street_names'] as List?)?.cast<String>() ?? const [];
    return Maneuver(
      kind: turnKindFromValhalla(type),
      valhallaType: type,
      instruction: m['instruction'] as String? ?? '',
      street: names.isEmpty ? '' : names.first,
      // Valhalla reports length in the requested unit; we always ask for km.
      lengthM: ((m['length'] as num?)?.toDouble() ?? 0) * 1000,
      timeS: (m['time'] as num?)?.toDouble() ?? 0,
      beginShapeIndex: (m['begin_shape_index'] as num?)?.toInt() ?? 0,
      endShapeIndex: (m['end_shape_index'] as num?)?.toInt() ?? 0,
      roundaboutExit: (m['roundabout_exit_count'] as num?)?.toInt() ?? 0,
      lanes: [
        for (final l in (m['lanes'] as List?) ?? const [])
          Lane.fromJson((l as Map).cast<String, dynamic>()),
      ],
    );
  }

  Map<String, dynamic> toJson() => {
    'type': valhallaType,
    'instruction': instruction,
    'street_names': [if (street.isNotEmpty) street],
    'length': lengthM / 1000,
    'time': timeS,
    'begin_shape_index': beginShapeIndex,
    'end_shape_index': endShapeIndex,
    if (roundaboutExit != 0) 'roundabout_exit_count': roundaboutExit,
    if (lanes.isNotEmpty) 'lanes': [for (final l in lanes) l.toJson()],
  };
}

/// A stretch of the route with a known speed limit (from OpenStreetMap
/// `maxspeed` through the proxy). Covers segments fromIndex up to, not
/// including, toIndex.
class SpeedLimitSpan {
  const SpeedLimitSpan(this.fromIndex, this.toIndex, this.kmh);
  final int fromIndex, toIndex, kmh;

  List<int> toJson() => [fromIndex, toIndex, kmh];
  factory SpeedLimitSpan.fromJson(List<dynamic> j) => SpeedLimitSpan(
    (j[0] as num).toInt(),
    (j[1] as num).toInt(),
    (j[2] as num).toInt(),
  );
}

/// A planned route: line, maneuvers and totals. Saved whole so riding needs
/// no network.
class PlannedRoute {
  PlannedRoute({
    required this.style,
    required this.profile,
    required this.shape,
    required this.maneuvers,
    required this.distanceM,
    required this.durationS,
    this.speedLimits = const [],
  });

  final RouteStyle style;
  final RouteProfile profile;
  final List<GeoPoint> shape;
  final List<Maneuver> maneuvers;
  final double distanceM, durationS;
  final List<SpeedLimitSpan> speedLimits;

  GeoPoint get start => shape.first;
  GeoPoint get end => shape.last;

  /// Parses one Valhalla `trip` (single leg, as the proxy asks for).
  factory PlannedRoute.fromValhallaTrip(
    Map<String, dynamic> trip, {
    required RouteStyle style,
    required RouteProfile profile,
    List<SpeedLimitSpan> speedLimits = const [],
  }) {
    final legs = (trip['legs'] as List).cast<Map<String, dynamic>>();
    final shape = <GeoPoint>[];
    final maneuvers = <Maneuver>[];
    for (final leg in legs) {
      final offset = shape.isEmpty ? 0 : shape.length - 1;
      final pts = decodePolyline(leg['shape'] as String);
      shape.addAll(shape.isEmpty ? pts : pts.skip(1));
      for (final m in (leg['maneuvers'] as List)) {
        final man = Maneuver.fromValhalla((m as Map).cast<String, dynamic>());
        // A via point shows up as an arrive + depart pair; skip both except
        // the final arrival and the first departure.
        if (maneuvers.isNotEmpty && man.kind == TurnKind.depart) continue;
        maneuvers.add(
          Maneuver(
            kind: man.kind,
            valhallaType: man.valhallaType,
            instruction: man.instruction,
            street: man.street,
            lengthM: man.lengthM,
            timeS: man.timeS,
            beginShapeIndex: man.beginShapeIndex + offset,
            endShapeIndex: man.endShapeIndex + offset,
            roundaboutExit: man.roundaboutExit,
            lanes: man.lanes,
          ),
        );
      }
    }
    // Drop intermediate arrivals (via points).
    for (var i = maneuvers.length - 2; i >= 0; i--) {
      if (maneuvers[i].kind == TurnKind.arrive) maneuvers.removeAt(i);
    }
    final summary = (trip['summary'] as Map?)?.cast<String, dynamic>() ?? {};
    return PlannedRoute(
      style: style,
      profile: profile,
      shape: shape,
      maneuvers: maneuvers,
      distanceM: ((summary['length'] as num?)?.toDouble() ?? 0) * 1000,
      durationS: (summary['time'] as num?)?.toDouble() ?? 0,
      speedLimits: speedLimits,
    );
  }

  Map<String, dynamic> toJson() => {
    'style': style.name,
    'profile': profile.name,
    'shape': encodePolyline(shape),
    'maneuvers': [for (final m in maneuvers) m.toJson()],
    'distanceM': distanceM,
    'durationS': durationS,
    'speedLimits': [for (final s in speedLimits) s.toJson()],
  };

  factory PlannedRoute.fromJson(Map<String, dynamic> j) => PlannedRoute(
    style: RouteStyle.values.byName(j['style'] as String),
    profile: RouteProfile.values.byName(j['profile'] as String),
    shape: decodePolyline(j['shape'] as String),
    maneuvers: [
      for (final m in j['maneuvers'] as List)
        Maneuver.fromValhalla((m as Map).cast<String, dynamic>()),
    ],
    distanceM: (j['distanceM'] as num).toDouble(),
    durationS: (j['durationS'] as num).toDouble(),
    speedLimits: [
      for (final s in (j['speedLimits'] as List?) ?? const [])
        SpeedLimitSpan.fromJson(s as List),
    ],
  );

  String encode() => jsonEncode(toJson());
  static PlannedRoute decode(String s) =>
      PlannedRoute.fromJson(jsonDecode(s) as Map<String, dynamic>);
}

/// A place picked in search, a saved place or a dropped pin.
class Place {
  const Place({
    required this.name,
    required this.point,
    this.detail = '',
    this.id,
    this.kind = PlaceKind.place,
  });

  final String name, detail;
  final GeoPoint point;

  /// Provider id for a search result, if any.
  final String? id;
  final PlaceKind kind;

  Map<String, dynamic> toJson() => {
    'name': name,
    'detail': detail,
    'lat': point.lat,
    'lng': point.lng,
    if (id != null) 'id': id,
    'kind': kind.name,
  };
  factory Place.fromJson(Map<String, dynamic> j) => Place(
    name: j['name'] as String? ?? '',
    detail: j['detail'] as String? ?? '',
    point: GeoPoint.fromJson(j),
    id: j['id'] as String?,
    kind: PlaceKind.values.asNameMap()[j['kind']] ?? PlaceKind.place,
  );
}

enum PlaceKind { place, fuel, food, hospital, police, mechanic, pin }

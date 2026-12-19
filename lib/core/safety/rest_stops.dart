import '../geo.dart';
import 'places.dart';

enum Washroom { confirmed, likely, unknown }

/// A scored rest stop (SDD, Key algorithms > Rest stops, stage 1).
class RestStop {
  const RestStop(this.place, this.score, this.washroom);
  final CorridorPlace place;
  final int score;
  final Washroom washroom;

  double get alongM => place.alongM;
}

/// Known Indian highway food and fuel brands are tagged `brand` in OSM;
/// any brand counts (a chain usually means standard washrooms).
bool _hasBrand(CorridorPlace p) => (p.tags['brand'] ?? '').isNotEmpty;

/// Scores one candidate, or null if it is dropped (`toilets=no`, known
/// closed, or not a rest stop kind).
RestStop? scoreStop(
  CorridorPlace p,
  List<CorridorPlace> toilets, {
  bool? openAtArrival,
}) {
  const kinds = {CorridorKind.services, CorridorKind.food, CorridorKind.fuel};
  if (!kinds.contains(p.kind)) return null;
  final t = p.tags;
  if (t['toilets'] == 'no') return null;
  if (openAtArrival == false) return null;
  var score = 0;
  final services = p.kind == CorridorKind.services;
  if (services) score += 3;
  final publicToiletNear = toilets.any(
    (x) => distanceM(x.point, p.point) <= 100,
  );
  final toiletTagged = t['toilets'] == 'yes';
  if (toiletTagged || publicToiletNear) score += 3;
  if (t['toilets:access'] == 'yes' || t['toilets:wheelchair'] == 'yes') {
    score += 1;
  }
  final brand = _hasBrand(p);
  if (brand) score += 2;
  final large = (p.areaM2 ?? 0) > 300 || t['parking'] != null;
  if (large) score += 1;
  if (openAtArrival == true) score += 1;
  final washroom = toiletTagged || publicToiletNear
      ? Washroom.confirmed
      : (services || brand || large)
      ? Washroom.likely
      : Washroom.unknown;
  return RestStop(p, score, washroom);
}

/// Every rest stop worth keeping in the trip pack: the best one or two in
/// every [stretchM] of the route, so there's always a "next decent stop".
List<RestStop> pickRestStops(
  List<CorridorPlace> along, {
  double stretchM = 35000,
  int perStretch = 2,
  int minScore = 3,
}) {
  final toilets = [
    for (final p in along)
      if (p.kind == CorridorKind.toilets) p,
  ];
  final scored = <RestStop>[for (final p in along) ?scoreStop(p, toilets)];
  final byStretch = <int, List<RestStop>>{};
  for (final s in scored) {
    if (s.score < minScore) continue;
    (byStretch[s.alongM ~/ stretchM] ??= []).add(s);
  }
  final out = <RestStop>[];
  for (final k in byStretch.keys.toList()..sort()) {
    final l = byStretch[k]!
      ..sort((a, b) {
        final c = b.score.compareTo(a.score);
        return c != 0 ? c : a.alongM.compareTo(b.alongM);
      });
    out.addAll(l.take(perStretch));
  }
  out.sort((a, b) => a.alongM.compareTo(b.alongM));
  return out;
}

/// What the Food + WC button offers.
class FoodStopPick {
  const FoodStopPick({this.stop, this.aheadM = 0, this.extraS = 0, this.note});
  final RestStop? stop;
  final double aheadM, extraS;

  /// "No confirmed WC for 60 km" when nothing qualifies.
  final String? note;
}

/// Food + WC button (SDD): stops ahead with a confirmed or likely washroom
/// within a 5 minute detour, best score first, then least added time. With
/// none, the nearest pump with toilets ahead, and a note.
FoodStopPick pickFoodStop(
  List<RestStop> stops,
  double riderAlongM, {
  double lookAheadM = 60000,
  double maxExtraS = 300,
  double detourSpeedMs = 7,
}) {
  double extra(RestStop s) =>
      s.place.offsetM < 60 ? 0 : 2 * s.place.offsetM / detourSpeedMs;
  final ahead = [
    for (final s in stops)
      if (s.alongM > riderAlongM &&
          s.alongM - riderAlongM <= lookAheadM &&
          s.washroom != Washroom.unknown &&
          extra(s) <= maxExtraS)
        s,
  ];
  if (ahead.isEmpty) {
    RestStop? pump;
    for (final s in stops) {
      if (s.alongM > riderAlongM &&
          s.place.kind == CorridorKind.fuel &&
          s.washroom == Washroom.confirmed) {
        pump = s;
        break;
      }
    }
    return FoodStopPick(
      stop: pump,
      aheadM: pump == null ? 0 : pump.alongM - riderAlongM,
      extraS: pump == null ? 0 : extra(pump),
      note: 'No confirmed WC for ${(lookAheadM / 1000).round()} km',
    );
  }
  // Rank by score, then by added time; prefer the nearer of equals.
  ahead.sort((a, b) {
    final c = b.score.compareTo(a.score);
    if (c != 0) return c;
    final e = extra(a).compareTo(extra(b));
    return e != 0 ? e : a.alongM.compareTo(b.alongM);
  });
  final best = ahead.first;
  return FoodStopPick(
    stop: best,
    aheadM: best.alongM - riderAlongM,
    extraS: extra(best),
  );
}

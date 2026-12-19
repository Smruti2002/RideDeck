import 'dart:math' as math;

import '../geo.dart';

/// A web-mercator tile.
class TileId {
  const TileId(this.z, this.x, this.y);
  final int z, x, y;
  @override
  bool operator ==(Object other) =>
      other is TileId && other.z == z && other.x == x && other.y == y;
  @override
  int get hashCode => Object.hash(z, x, y);
}

int lngToTileX(double lng, int z) =>
    ((lng + 180) / 360 * (1 << z)).floor().clamp(0, (1 << z) - 1);

int latToTileY(double lat, int z) {
  final r = lat * math.pi / 180;
  final n = (1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) / 2;
  return (n * (1 << z)).floor().clamp(0, (1 << z) - 1);
}

Iterable<TileId> tilesInBounds(GeoBounds b, int z) sync* {
  final x0 = lngToTileX(b.west, z), x1 = lngToTileX(b.east, z);
  final y0 = latToTileY(b.north, z), y1 = latToTileY(b.south, z);
  for (var x = x0; x <= x1; x++) {
    for (var y = y0; y <= y1; y++) {
      yield TileId(z, x, y);
    }
  }
}

/// One box MapLibre downloads as an offline region.
class CorridorRegion {
  const CorridorRegion(this.bounds, this.tileCount);
  final GeoBounds bounds;

  /// Tiles this box needs that earlier boxes of the pack don't already cover.
  final int tileCount;
}

/// A group of regions downloaded as one batch, within the tile server's
/// per-download limit.
class CorridorPart {
  CorridorPart(this.index);
  final int index;
  final List<CorridorRegion> regions = [];
  int tiles = 0;
  int get estimatedBytes => tiles * TripPackPlan.bytesPerTile;
}

class TripPackPlan {
  TripPackPlan(this.parts, this.minZoom, this.maxZoom);
  final List<CorridorPart> parts;
  final int minZoom, maxZoom;

  int get tiles => parts.fold(0, (a, p) => a + p.tiles);
  int get estimatedBytes => parts.fold(0, (a, p) => a + p.estimatedBytes);

  /// Average vector tile size used for the size shown before a download.
  /// An estimate until real packs are measured (see SDD, Offline trip pack).
  static const bytesPerTile = 18 * 1024;
}

/// Plans the offline trip pack for a route: the line plus [sideM] on each
/// side ([endsM] near the start and the end), at [minZoom]..[maxZoom],
/// split into parts of at most [maxTilesPerPart] tiles and
/// [maxBytesPerPart] estimated bytes (OpenFreeMap: 3,000 tiles or 50 MB per
/// download; we keep a margin).
///
/// MapLibre downloads boxes, not corridors, so the line is cut into short
/// stretches of at most [stretchM], each wrapped in its own box. Short boxes
/// keep a diagonal route from pulling in big empty corners. Tiles are counted
/// only up to [sourceMaxZoom]: the tile server has no deeper tiles, and
/// MapLibre draws zoom 15 from zoom 14 data.
TripPackPlan planCorridor(
  List<GeoPoint> line, {
  double sideM = 3000,
  double endsM = 10000,
  double endsWithinM = 5000,
  int minZoom = 5,
  int maxZoom = 15,
  int sourceMaxZoom = 14,
  double stretchM = 15000,
  int maxTilesPerPart = 2800,
  int maxBytesPerPart = 45 * 1024 * 1024,
}) {
  final parts = <CorridorPart>[];
  if (line.isEmpty) return TripPackPlan(parts, minZoom, maxZoom);

  final total = _length(line);
  final countTo = math.min(maxZoom, sourceMaxZoom);
  final seen = <TileId>{};

  // Cut the line into stretches.
  final stretches = <List<GeoPoint>>[];
  var cur = <GeoPoint>[line.first];
  var curLen = 0.0;
  for (var i = 1; i < line.length; i++) {
    final d = distanceM(line[i - 1], line[i]);
    if (curLen + d > stretchM && cur.length > 1) {
      stretches.add(cur);
      cur = [line[i - 1]];
      curLen = 0;
    }
    // Very long straight segments get split too.
    if (d > stretchM) {
      final n = (d / stretchM).ceil();
      for (var k = 1; k < n; k++) {
        cur.add(lerpPoint(line[i - 1], line[i], k / n));
        stretches.add(cur);
        cur = [cur.last];
      }
      curLen = d / n;
    } else {
      curLen += d;
    }
    cur.add(line[i]);
  }
  if (cur.length > 1 || stretches.isEmpty) stretches.add(cur);

  // Box each stretch, with the bigger margin near the start and end.
  final boxes = <GeoBounds>[];
  var walked = 0.0;
  for (final s in stretches) {
    final len = _length(s);
    final nearEnds = walked < endsWithinM || walked + len > total - endsWithinM;
    boxes.add(GeoBounds.around(s).expand(nearEnds ? endsM : sideM));
    walked += len;
  }

  var part = CorridorPart(0);
  for (final b in boxes) {
    final fresh = <TileId>{};
    for (var z = minZoom; z <= countTo; z++) {
      for (final t in tilesInBounds(b, z)) {
        if (!seen.contains(t)) fresh.add(t);
      }
    }
    final add = fresh.length;
    final tooBig =
        part.tiles + add > maxTilesPerPart ||
        (part.tiles + add) * TripPackPlan.bytesPerTile > maxBytesPerPart;
    if (tooBig && part.regions.isNotEmpty) {
      parts.add(part);
      part = CorridorPart(parts.length);
    }
    seen.addAll(fresh);
    part.regions.add(CorridorRegion(b, add));
    part.tiles += add;
  }
  if (part.regions.isNotEmpty) parts.add(part);
  return TripPackPlan(parts, minZoom, maxZoom);
}

double _length(List<GeoPoint> l) {
  var d = 0.0;
  for (var i = 1; i < l.length; i++) {
    d += distanceM(l[i - 1], l[i]);
  }
  return d;
}

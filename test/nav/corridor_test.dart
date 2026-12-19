import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/geo.dart';
import 'package:ridedeck/core/nav/corridor.dart';
import 'package:ridedeck/dev/fixture_route.dart';

/// A wiggly line of [km] going north-north-east from Bengaluru.
List<GeoPoint> longRoute(double km) {
  final pts = <GeoPoint>[const GeoPoint(12.97, 77.59)];
  var b = 15.0;
  for (var d = 0.0; d < km * 1000; d += 500) {
    b = 15 + 25 * ((d ~/ 7000).isEven ? 1 : -1);
    pts.add(offsetPoint(pts.last, b, 500));
  }
  return pts;
}

void main() {
  test('a city commute is one part of a few MB', () {
    final plan = planCorridor(FixtureRoute.route().shape);
    expect(plan.parts, hasLength(1));
    expect(plan.tiles, lessThan(2800));
    expect(plan.estimatedBytes, lessThan(15 * 1024 * 1024));
  });

  test('every point of the route has 3 km of map on each side', () {
    final line = longRoute(120);
    final plan = planCorridor(line);
    final boxes = [
      for (final p in plan.parts) ...p.regions.map((r) => r.bounds),
    ];
    for (final p in line) {
      for (final bearing in [0.0, 90.0, 180.0, 270.0]) {
        final side = offsetPoint(p, bearing, 2900);
        expect(boxes.any((b) => b.contains(side)), isTrue, reason: '$side');
      }
    }
  });

  test('the start and end get 10 km', () {
    final line = longRoute(60);
    final plan = planCorridor(line);
    final boxes = [
      for (final p in plan.parts) ...p.regions.map((r) => r.bounds),
    ];
    for (final end in [line.first, line.last]) {
      final far = offsetPoint(end, 270, 9500);
      expect(boxes.any((b) => b.contains(far)), isTrue);
    }
    final mid = line[line.length ~/ 2];
    final far = offsetPoint(mid, 270, 9500);
    expect(boxes.any((b) => b.contains(far)), isFalse);
  });

  test('Manali to Leh length stays under the download limit per part', () {
    final plan = planCorridor(longRoute(480));
    for (final p in plan.parts) {
      expect(p.tiles, lessThanOrEqualTo(2800));
      expect(p.estimatedBytes, lessThanOrEqualTo(45 * 1024 * 1024));
    }
    // A tighter limit splits it into numbered parts.
    final split = planCorridor(longRoute(480), maxTilesPerPart: 300);
    expect(split.parts.length, greaterThan(2));
    for (final p in split.parts) {
      expect(p.tiles, lessThanOrEqualTo(300));
    }
    expect(split.tiles, plan.tiles);
    // Close to the SDD's 0.1 to 0.2 MB per km estimate.
    final mbPerKm = plan.estimatedBytes / 1024 / 1024 / 480;
    expect(mbPerKm, inInclusiveRange(0.03, 0.3));
  });

  test('tiles are not counted twice where boxes overlap', () {
    final line = longRoute(40);
    final plan = planCorridor(line);
    final all = <TileId>{};
    for (final p in plan.parts) {
      for (final r in p.regions) {
        for (var z = 5; z <= 14; z++) {
          all.addAll(tilesInBounds(r.bounds, z));
        }
      }
    }
    expect(plan.tiles, all.length);
  });

  test('tile maths matches the web-mercator scheme', () {
    // Bengaluru at zoom 10.
    expect(lngToTileX(77.59, 10), 732);
    expect(latToTileY(12.97, 10), 474);
  });
}

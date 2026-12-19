import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/geo.dart';
import 'package:ridedeck/core/nav/banner_text.dart';
import 'package:ridedeck/core/nav/route.dart';
import 'package:ridedeck/core/nav/route_progress.dart';
import 'package:ridedeck/dev/fixture_route.dart';

void main() {
  test('banner shows the right turn all the way along the route', () {
    final f = RouteFollower(FixtureRoute.route());
    final corners = [for (final c in FixtureRoute.corners) c.$1];
    final seen = <String>[];
    for (final fix in FixtureRoute.ride()) {
      final s = f.update(fix.point);
      final line = bannerLine(
        s.next,
        destinationName: FixtureRoute.destinationName,
      );
      if (seen.isEmpty || seen.last != line) seen.add(line);
      // Whatever the banner shows must be the first corner still ahead.
      final nextCorner = corners[s.nextIndex];
      final aheadM = distanceM(fix.point, nextCorner);
      expect(
        (s.distanceToNextM - aheadM).abs(),
        lessThan(25),
        reason: 'at ${fix.point}',
      );
    }
    expect(seen, FixtureRoute.expectedBanners);
  });

  test('remaining distance and time go down and reach zero', () {
    final f = RouteFollower(FixtureRoute.route());
    final fixes = FixtureRoute.ride();
    final first = f.update(fixes.first.point);
    expect(first.remainingM, closeTo(f.geometry.lengthM, 5));
    expect(first.remainingS, closeTo(f.route.durationS, 5));
    var prev = first;
    for (final fix in fixes.skip(1)) {
      final s = f.update(fix.point);
      expect(s.remainingM, lessThanOrEqualTo(prev.remainingM + 0.5));
      prev = s;
    }
    expect(prev.remainingM, lessThan(10));
    expect(prev.arrived, isTrue);
  });

  test('then-line appears only when the next turn follows closely', () {
    final f = RouteFollower(FixtureRoute.route());
    final s = f.update(FixtureRoute.corners.first.$1);
    // Corner 2 is 1.2 km after corner 1: too far for a "then" line.
    expect(s.then, isNull);
  });

  test('GPS jitter near a turn already taken does not bring it back', () {
    final f = RouteFollower(FixtureRoute.route());
    final fixes = FixtureRoute.ride();
    // Ride until 100 m past the first turn.
    final corner = FixtureRoute.corners[1].$1;
    var i = 0;
    while (distanceM(fixes[i].point, corner) > 5) {
      f.update(fixes[i++].point);
    }
    for (var k = 0; k < 12; k++) {
      f.update(fixes[i++].point);
    }
    expect(f.update(fixes[i].point).next.kind, TurnKind.right);
    // A fix that jumps back to just before the corner.
    final jitter = offsetPoint(corner, 180, 15);
    expect(f.update(jitter).next.kind, TurnKind.right);
  });

  test('speed limit comes from the span under the rider', () {
    final f = RouteFollower(FixtureRoute.route());
    expect(f.update(FixtureRoute.corners.first.$1).speedLimitKmh, 40);
    expect(f.update(FixtureRoute.corners[3].$1).speedLimitKmh, isNull);
  });

  test('snap measures the distance off the line', () {
    final g = RouteGeometry(FixtureRoute.route().shape);
    final p = offsetPoint(FixtureRoute.corners.first.$1, 90, 80);
    expect(g.snap(p).offsetM, closeTo(80, 2));
  });
}

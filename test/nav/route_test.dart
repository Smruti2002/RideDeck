import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/nav/route.dart';
import 'package:ridedeck/dev/fixture_route.dart';
import 'package:ridedeck/services/map/map_services.dart';

void main() {
  test('parses a Valhalla trip into maneuvers and a line', () {
    final r = FixtureRoute.route();
    expect(r.maneuvers.map((m) => m.kind).toList(), [
      TurnKind.depart,
      TurnKind.left,
      TurnKind.right,
      TurnKind.slightRight,
      TurnKind.roundabout,
      TurnKind.keepLeft,
      TurnKind.right,
      TurnKind.arrive,
    ]);
    expect(r.maneuvers[1].street, '100 Feet Road');
    expect(r.maneuvers[4].roundaboutExit, 2);
    expect(r.maneuvers[5].lanes, hasLength(3));
    expect(r.distanceM, greaterThan(5000));
    expect(r.shape.length, greaterThan(200));
    expect(r.maneuvers.last.beginShapeIndex, r.shape.length - 1);
  });

  test('survives saving and loading', () {
    final r = FixtureRoute.route();
    final back = PlannedRoute.decode(r.encode());
    expect(back.shape.length, r.shape.length);
    expect(back.maneuvers.length, r.maneuvers.length);
    expect(back.maneuvers[5].lanes.first.active, 16);
    expect(back.distanceM, closeTo(r.distanceM, 0.01));
    expect(back.speedLimits.single.kmh, 40);
  });

  test('via points: middle arrive and depart are merged away', () {
    final trip = FixtureRoute.valhallaTrip();
    final leg = (trip['legs'] as List).first as Map<String, dynamic>;
    final twoLegs = {
      'legs': [leg, leg],
      'summary': trip['summary'],
    };
    final r = PlannedRoute.fromValhallaTrip(
      twoLegs,
      style: RouteStyle.fastest,
      profile: RouteProfile.motorcycle,
    );
    expect(r.maneuvers.where((m) => m.kind == TurnKind.depart), hasLength(1));
    expect(r.maneuvers.where((m) => m.kind == TurnKind.arrive), hasLength(1));
    // Second leg's indexes are shifted past the first leg's shape.
    expect(r.maneuvers.last.beginShapeIndex, r.shape.length - 1);
  });

  test("reads the proxy's response for each style", () {
    final m = parseRouteResponse({
      'routes': {
        'fastest': {
          'trip': FixtureRoute.valhallaTrip(),
          'speedLimits': [
            [0, 10, 50],
          ],
        },
        'fun': {'trip': FixtureRoute.valhallaTrip()},
        'simple': null,
      },
    }, RouteProfile.motorcycle);
    expect(m.keys, [RouteStyle.fastest, RouteStyle.fun]);
    expect(m[RouteStyle.fastest]!.speedLimits.single.kmh, 50);
  });
}

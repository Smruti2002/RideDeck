import 'dart:async';

import '../core/geo.dart';
import '../core/nav/route.dart';
import '../core/safety/places.dart';
import '../services/map/map_services.dart';
import '../services/map/proxy_client.dart';
import 'fixture_route.dart';

/// Routing without the proxy: the fixture route from its start, or a
/// straight two-step route from anywhere else (enough to test reroutes).
/// Build the app with `--dart-define=FIXTURE_ROUTING=true` to use it on the
/// emulator together with the GPX files in test_data/gpx.
class FixtureRoutingService implements RoutingService {
  bool online = true;
  int calls = 0;
  final List<GeoPoint> lastVia = [];

  @override
  Future<Map<RouteStyle, PlannedRoute>> routes({
    required GeoPoint from,
    required GeoPoint to,
    List<GeoPoint> via = const [],
    double? headingDeg,
    required RouteProfile profile,
    List<RouteStyle> styles = RouteStyle.values,
  }) async {
    calls++;
    lastVia
      ..clear()
      ..addAll(via);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (!online) throw const ProxyException(ProxyFailure.offline);
    final start = FixtureRoute.corners.first.$1;
    if (distanceM(from, start) < 300 && via.isEmpty) {
      final all = FixtureRoute.routes(profile);
      return {for (final s in styles) s: all[s]!};
    }
    final corners = <(GeoPoint, int, String, int)>[
      (from, 1, 'Detour', 0),
      for (final v in via) (v, 10, 'Pump road', 0),
      (to, 4, '', 0),
    ];
    final trip = FixtureRoute.valhallaTrip(c: corners);
    return {
      for (final s in styles)
        s: PlannedRoute.fromValhallaTrip(trip, style: s, profile: profile),
    };
  }
}

/// Search without the proxy: the fixture destination for any text, and one
/// pump next to the route.
class FixtureSearchService implements SearchService {
  bool online = true;

  static const pump = Place(
    name: 'Indian Oil',
    detail: 'CMH Road',
    point: GeoPoint(12.98300, 77.63030),
    id: 'fixture:pump',
    kind: PlaceKind.fuel,
  );

  void _check() {
    if (!online) throw const ProxyException(ProxyFailure.offline);
  }

  @override
  Future<List<Place>> suggest(String text, {GeoPoint? near}) async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    _check();
    return [FixtureRoute.destination];
  }

  @override
  Future<Place?> reverse(GeoPoint p) async {
    _check();
    return Place(name: 'Pin near Hennur', point: p, kind: PlaceKind.pin);
  }

  @override
  Future<List<Place>> nearby(PlaceKind kind, GeoPoint near) async {
    _check();
    return switch (kind) {
      PlaceKind.fuel => [pump],
      PlaceKind.hospital => [
        Place(
          name: 'Fixture Hospital',
          point: offsetPoint(near, 45, 1200),
          kind: PlaceKind.hospital,
        ),
      ],
      _ => const [],
    };
  }

  /// Places along any route: a pump, a food plaza with toilets, a dhaba,
  /// a hospital, a police station and a mechanic, spread along the line.
  @override
  Future<List<CorridorPlace>> corridor(List<GeoPoint> shape) async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    _check();
    GeoPoint at(double f, double sideM) {
      final i = ((shape.length - 1) * f).round();
      return sideM == 0 ? shape[i] : offsetPoint(shape[i], 90, sideM);
    }

    return [
      CorridorPlace(
        id: 'fx:fuel',
        kind: CorridorKind.fuel,
        name: pump.name,
        point: at(0.4, 30),
        tags: const {
          'amenity': 'fuel',
          'brand': 'Indian Oil',
          'toilets': 'yes',
        },
      ),
      CorridorPlace(
        id: 'fx:plaza',
        kind: CorridorKind.services,
        name: 'Hennur Food Plaza',
        point: at(0.6, 80),
        tags: const {'highway': 'services', 'toilets': 'yes', 'brand': 'A2B'},
        areaM2: 900,
      ),
      CorridorPlace(
        id: 'fx:dhaba',
        kind: CorridorKind.food,
        name: 'Roadside Dhaba',
        point: at(0.5, 40),
        tags: const {'amenity': 'restaurant'},
      ),
      CorridorPlace(
        id: 'fx:hospital',
        kind: CorridorKind.hospital,
        name: 'Hennur Hospital',
        point: at(0.3, 300),
        tags: const {'amenity': 'hospital', 'phone': '+91 80 0000 0000'},
      ),
      CorridorPlace(
        id: 'fx:police',
        kind: CorridorKind.police,
        name: 'Hennur Police Station',
        point: at(0.7, 200),
        tags: const {'amenity': 'police'},
      ),
      CorridorPlace(
        id: 'fx:mechanic',
        kind: CorridorKind.mechanic,
        name: 'Bike Point Garage',
        point: at(0.5, 150),
        tags: const {'shop': 'motorcycle_repair'},
      ),
    ];
  }
}

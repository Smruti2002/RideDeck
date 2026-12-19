import 'dart:async';

import '../core/geo.dart';
import '../core/nav/route.dart';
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
    return kind == PlaceKind.fuel ? [pump] : const [];
  }
}

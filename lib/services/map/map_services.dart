import '../../core/geo.dart';
import '../../core/nav/polyline.dart';
import '../../core/nav/route.dart';
import '../../core/safety/places.dart';
import 'proxy_client.dart';

/// Search through the proxy (Geoapify first; see SDD, Maps, search and
/// routing). Screens only see this interface, so the provider can change.
abstract class SearchService {
  Future<List<Place>> suggest(String text, {GeoPoint? near});
  Future<Place?> reverse(GeoPoint p);

  /// Nearby places of a kind, e.g. fuel pumps.
  Future<List<Place>> nearby(PlaceKind kind, GeoPoint near);

  /// Pumps, rest stops, hospitals, police and mechanics within 2 km of a
  /// route, from OpenStreetMap (saved in the trip pack).
  Future<List<CorridorPlace>> corridor(List<GeoPoint> shape);
}

abstract class RoutingService {
  /// One route per style, as many as the provider returned.
  Future<Map<RouteStyle, PlannedRoute>> routes({
    required GeoPoint from,
    required GeoPoint to,
    List<GeoPoint> via = const [],
    double? headingDeg,
    required RouteProfile profile,
    List<RouteStyle> styles = RouteStyle.values,
  });
}

class ProxySearchService implements SearchService {
  ProxySearchService(this.proxy);
  final ProxyClient proxy;

  /// The proxy also rounds this, but we never send more than it needs.
  static String _round(double v) => v.toStringAsFixed(2);

  List<Place> _places(Map<String, dynamic> r, PlaceKind kind) => [
    for (final p in (r['results'] as List? ?? const []))
      Place.fromJson({
        ...(p as Map).cast<String, dynamic>(),
        'kind': kind.name,
      }),
  ];

  @override
  Future<List<Place>> suggest(String text, {GeoPoint? near}) async {
    final r = await proxy.get('suggest', {
      'q': text,
      if (near != null) 'lat': _round(near.lat),
      if (near != null) 'lng': _round(near.lng),
    });
    return _places(r, PlaceKind.place);
  }

  @override
  Future<Place?> reverse(GeoPoint p) async {
    final r = await proxy.get('reverse', {
      'lat': p.lat.toStringAsFixed(5),
      'lng': p.lng.toStringAsFixed(5),
    });
    final l = _places(r, PlaceKind.pin);
    return l.isEmpty ? null : l.first;
  }

  @override
  Future<List<Place>> nearby(PlaceKind kind, GeoPoint near) async {
    final r = await proxy.get('nearby', {
      'kind': kind.name,
      'lat': near.lat.toStringAsFixed(3),
      'lng': near.lng.toStringAsFixed(3),
    });
    return _places(r, kind);
  }

  @override
  Future<List<CorridorPlace>> corridor(List<GeoPoint> shape) async {
    final r = await proxy.post('corridor', {
      'shape': encodePolyline(shape),
    }, timeout: const Duration(seconds: 100));
    return [
      for (final p in (r['places'] as List? ?? const []))
        ?CorridorPlace.fromJson((p as Map).cast<String, dynamic>()),
    ];
  }
}

class ProxyRoutingService implements RoutingService {
  ProxyRoutingService(this.proxy);
  final ProxyClient proxy;

  @override
  Future<Map<RouteStyle, PlannedRoute>> routes({
    required GeoPoint from,
    required GeoPoint to,
    List<GeoPoint> via = const [],
    double? headingDeg,
    required RouteProfile profile,
    List<RouteStyle> styles = RouteStyle.values,
  }) async {
    final r = await proxy.post('route', {
      'from': from.toJson(),
      'to': to.toJson(),
      'via': [for (final v in via) v.toJson()],
      if (headingDeg != null) 'heading': headingDeg.round(),
      'profile': profile.name,
      'styles': [for (final s in styles) s.name],
    });
    return parseRouteResponse(r, profile);
  }
}

/// Parses the proxy's `{routes: {fastest: {trip, speedLimits}, ...}}`.
Map<RouteStyle, PlannedRoute> parseRouteResponse(
  Map<String, dynamic> r,
  RouteProfile profile,
) {
  final out = <RouteStyle, PlannedRoute>{};
  final routes = (r['routes'] as Map?)?.cast<String, dynamic>() ?? {};
  for (final s in RouteStyle.values) {
    final e = (routes[s.name] as Map?)?.cast<String, dynamic>();
    if (e == null || e['trip'] == null) continue;
    out[s] = PlannedRoute.fromValhallaTrip(
      (e['trip'] as Map).cast<String, dynamic>(),
      style: s,
      profile: profile,
      speedLimits: [
        for (final l in (e['speedLimits'] as List?) ?? const [])
          SpeedLimitSpan.fromJson(l as List),
      ],
    );
  }
  return out;
}

import 'package:flutter/widgets.dart';

import '../../core/geo.dart';
import '../../core/nav/route.dart';

enum PinKind { destination, start, fuel, pin }

class MapPin {
  const MapPin(this.point, this.kind, {this.label = ''});
  final GeoPoint point;
  final PinKind kind;
  final String label;
}

/// How the camera behaves.
sealed class MapCamera {
  const MapCamera();
}

/// Heading-up, bike low on the screen, zoom by speed.
class FollowCamera extends MapCamera {
  const FollowCamera({required this.zoom});
  final double zoom;
}

/// Show a whole area (route preview).
class FitCamera extends MapCamera {
  const FitCamera(this.bounds);
  final GeoBounds bounds;
}

/// North-up around a point.
class CenterCamera extends MapCamera {
  const CenterCamera(this.center, {this.zoom = 14});
  final GeoPoint center;
  final double zoom;
}

/// Everything a map view draws. The same scene drives the MapLibre view on
/// the phone and the schematic view in widget tests.
class MapScene {
  const MapScene({
    required this.night,
    required this.camera,
    this.route,
    this.alternatives = const [],
    this.doneAlongM = 0,
    this.bike,
    this.headingDeg = 0,
    this.pins = const [],
    this.gestures = true,
    this.insets = EdgeInsets.zero,
  });

  final bool night;
  final MapCamera camera;

  /// The route in orange, with the part already ridden in grey.
  final PlannedRoute? route;

  /// Other styles' routes, in grey (preview).
  final List<PlannedRoute> alternatives;
  final double doneAlongM;
  final GeoPoint? bike;
  final double headingDeg;
  final List<MapPin> pins;

  /// Pan and zoom by hand. Off above 10 km/h and while rain lock is on.
  final bool gestures;

  /// Room covered by panels, kept clear when fitting the route.
  final EdgeInsets insets;
}

typedef MapViewBuilder =
    Widget Function(
      BuildContext context,
      MapScene scene, {
      void Function(GeoPoint p)? onLongPress,
    });

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../../core/geo.dart';
import '../../core/nav/camera.dart';
import '../../core/nav/route.dart';
import '../../core/nav/route_progress.dart';
import '../../services/map/provider_config.dart';
import '../theme.dart';
import 'map_scene.dart';

/// The real map: MapLibre with OpenFreeMap vector tiles.
class MapLibreMapView extends StatefulWidget {
  const MapLibreMapView(
    this.scene, {
    super.key,
    this.config = MapProviderConfig.defaults,
    this.onLongPress,
  });

  final MapScene scene;
  final MapProviderConfig config;
  final void Function(GeoPoint p)? onLongPress;

  @override
  State<MapLibreMapView> createState() => _MapLibreMapViewState();
}

class _MapLibreMapViewState extends State<MapLibreMapView> {
  ml.MapLibreMapController? _ctl;
  bool _styleReady = false;
  DateTime? _userMovedAt;
  Timer? _recentre;
  double _viewHeight = 600;

  // What is on the map now, to skip unchanged updates.
  Object? _shownRoute;
  List<PlannedRoute>? _shownAlts;
  double _shownDone = -1;
  List<MapPin>? _shownPins;

  /// After the rider pans while stopped, follow resumes after this long.
  static const recentreAfter = Duration(seconds: 8);

  static ml.LatLng _ll(GeoPoint p) => ml.LatLng(p.lat, p.lng);
  static List<List<double>> _coords(List<GeoPoint> l) => [
    for (final p in l) [p.lng, p.lat],
  ];
  static Map<String, dynamic> _fc(List<Map<String, dynamic>> f) => {
    'type': 'FeatureCollection',
    'features': f,
  };
  static Map<String, dynamic> _lineFeature(List<GeoPoint> l) => {
    'type': 'Feature',
    'properties': <String, dynamic>{},
    'geometry': {'type': 'LineString', 'coordinates': _coords(l)},
  };

  @override
  void didUpdateWidget(covariant MapLibreMapView old) {
    super.didUpdateWidget(old);
    if (old.scene.night != widget.scene.night) {
      // Style reload wipes our layers; they come back in _onStyleLoaded.
      _styleReady = false;
      _shownRoute = null;
      _shownAlts = null;
      _shownPins = null;
      _shownDone = -1;
    }
    _sync();
  }

  @override
  void dispose() {
    _recentre?.cancel();
    super.dispose();
  }

  Future<void> _onStyleLoaded() async {
    final c = _ctl;
    if (c == null) return;
    final col = widget.scene.night ? RideColors.dark : RideColors.day;
    try {
      await c.addImage('puck', await _puckImage(col.puck));
      for (final id in ['alts', 'route', 'done', 'pins', 'bike']) {
        await c.addGeoJsonSource(id, _fc(const []));
      }
      await c.addLineLayer(
        'alts',
        'alts-line',
        ml.LineLayerProperties(
          lineColor: col.alt.toHexStringRGB(),
          lineWidth: 6,
          lineOpacity: 0.8,
          lineCap: 'round',
          lineJoin: 'round',
        ),
      );
      await c.addLineLayer(
        'route',
        'route-case',
        ml.LineLayerProperties(
          lineColor: col.routeCase.toHexStringRGB(),
          lineWidth: 12,
          lineCap: 'round',
          lineJoin: 'round',
        ),
      );
      await c.addLineLayer(
        'route',
        'route-line',
        ml.LineLayerProperties(
          lineColor: col.route.toHexStringRGB(),
          lineWidth: 8,
          lineCap: 'round',
          lineJoin: 'round',
        ),
      );
      await c.addLineLayer(
        'done',
        'done-line',
        ml.LineLayerProperties(
          lineColor: col.routeDone.toHexStringRGB(),
          lineWidth: 8,
          lineCap: 'round',
          lineJoin: 'round',
        ),
      );
      await c.addCircleLayer(
        'pins',
        'pins-circle',
        ml.CircleLayerProperties(
          circleRadius: 11,
          circleColor: [
            'match',
            ['get', 'kind'],
            'fuel',
            col.ink.toHexStringRGB(),
            col.route.toHexStringRGB(),
          ],
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 3,
        ),
      );
      await c.addSymbolLayer(
        'bike',
        'bike-puck',
        const ml.SymbolLayerProperties(
          iconImage: 'puck',
          iconRotate: ['get', 'bearing'],
          iconRotationAlignment: 'map',
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
        ),
      );
      _styleReady = true;
      _sync(force: true);
    } catch (e) {
      debugPrint('map style setup failed: $e');
    }
  }

  /// A white-ringed arrow, drawn once.
  static Future<Uint8List> _puckImage(Color fill) async {
    const s = 72.0;
    final rec = ui.PictureRecorder();
    final cv = Canvas(rec);
    cv.drawCircle(
      const Offset(s / 2, s / 2),
      32,
      Paint()..color = Colors.white,
    );
    cv.drawCircle(const Offset(s / 2, s / 2), 26, Paint()..color = fill);
    final arrow = Path()
      ..moveTo(s / 2, s / 2 - 17)
      ..lineTo(s / 2 + 13, s / 2 + 15)
      ..lineTo(s / 2, s / 2 + 8)
      ..lineTo(s / 2 - 13, s / 2 + 15)
      ..close();
    cv.drawPath(arrow, Paint()..color = Colors.white);
    final img = await rec.endRecording().toImage(s.toInt(), s.toInt());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  Future<void> _sync({bool force = false}) async {
    final c = _ctl;
    if (c == null || !_styleReady) return;
    final s = widget.scene;
    try {
      final r = s.route;
      if (force || !identical(r, _shownRoute)) {
        _shownRoute = r;
        _shownDone = -1;
        await c.setGeoJsonSource(
          'route',
          _fc([if (r != null) _lineFeature(r.shape)]),
        );
      }
      if (r != null && (s.doneAlongM - _shownDone).abs() > 5) {
        _shownDone = s.doneAlongM;
        final g = RouteGeometry(r.shape);
        final done = <GeoPoint>[
          for (var i = 0; i < r.shape.length; i++)
            if (g.cumulative[i] <= s.doneAlongM) r.shape[i],
          g.pointAt(s.doneAlongM),
        ];
        await c.setGeoJsonSource('done', _fc([_lineFeature(done)]));
      }
      if (force || !identical(s.alternatives, _shownAlts)) {
        _shownAlts = s.alternatives;
        await c.setGeoJsonSource(
          'alts',
          _fc([for (final a in s.alternatives) _lineFeature(a.shape)]),
        );
      }
      if (force || !identical(s.pins, _shownPins)) {
        _shownPins = s.pins;
        await c.setGeoJsonSource(
          'pins',
          _fc([
            for (final p in s.pins)
              {
                'type': 'Feature',
                'properties': {'kind': p.kind.name},
                'geometry': {
                  'type': 'Point',
                  'coordinates': [p.point.lng, p.point.lat],
                },
              },
          ]),
        );
      }
      final b = s.bike;
      await c.setGeoJsonSource(
        'bike',
        _fc([
          if (b != null)
            {
              'type': 'Feature',
              'properties': {'bearing': s.headingDeg},
              'geometry': {
                'type': 'Point',
                'coordinates': [b.lng, b.lat],
              },
            },
        ]),
      );
      await _moveCamera(force: force);
    } catch (e) {
      debugPrint('map sync failed: $e');
    }
  }

  MapCamera? _lastCamera;

  Future<void> _moveCamera({bool force = false}) async {
    final c = _ctl!;
    final s = widget.scene;
    final cam = s.camera;
    final moved = _userMovedAt;
    if (moved != null &&
        DateTime.now().difference(moved) < recentreAfter &&
        s.gestures) {
      return; // the rider is looking around
    }
    switch (cam) {
      case FollowCamera(:final zoom):
        final b = s.bike;
        if (b == null) return;
        final target = followTarget(b, s.headingDeg, zoom, _viewHeight);
        await c.animateCamera(
          ml.CameraUpdate.newCameraPosition(
            ml.CameraPosition(
              target: _ll(target),
              zoom: zoom,
              bearing: s.headingDeg,
            ),
          ),
          duration: const Duration(milliseconds: 900),
        );
      case FitCamera(:final bounds):
        if (!force &&
            _lastCamera is FitCamera &&
            (_lastCamera as FitCamera).bounds == bounds) {
          return;
        }
        await c.animateCamera(
          ml.CameraUpdate.newLatLngBounds(
            ml.LatLngBounds(
              southwest: ml.LatLng(bounds.south, bounds.west),
              northeast: ml.LatLng(bounds.north, bounds.east),
            ),
            left: s.insets.left + 40,
            top: s.insets.top + 40,
            right: s.insets.right + 40,
            bottom: s.insets.bottom + 40,
          ),
        );
      case CenterCamera(:final center, :final zoom):
        if (!force && _lastCamera is CenterCamera) return;
        await c.animateCamera(
          ml.CameraUpdate.newCameraPosition(
            ml.CameraPosition(target: _ll(center), zoom: zoom),
          ),
        );
    }
    _lastCamera = cam;
  }

  void _onMoveStarted(ml.CameraMoveReason reason) {
    if (reason != ml.CameraMoveReason.gesture) return;
    _userMovedAt = DateTime.now();
    _recentre?.cancel();
    _recentre = Timer(recentreAfter, () {
      _userMovedAt = null;
      if (mounted) _sync(force: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scene;
    final g = s.gestures;
    final cam = s.camera;
    final start = switch (cam) {
      CenterCamera(:final center, :final zoom) => ml.CameraPosition(
        target: _ll(center),
        zoom: zoom,
      ),
      _ => ml.CameraPosition(
        target: _ll(s.bike ?? s.route?.start ?? const GeoPoint(12.97, 77.59)),
        zoom: cam is FollowCamera ? cam.zoom : 12,
        bearing: cam is FollowCamera ? s.headingDeg : 0,
      ),
    };
    return LayoutBuilder(
      builder: (context, box) {
        _viewHeight = box.maxHeight.isFinite ? box.maxHeight : 600;
        return ml.MapLibreMap(
          styleString: s.night
              ? widget.config.nightStyleUrl
              : widget.config.dayStyleUrl,
          initialCameraPosition: start,
          onMapCreated: (c) => _ctl = c,
          onStyleLoadedCallback: _onStyleLoaded,
          onCameraMoveStarted: _onMoveStarted,
          onMapLongClick: widget.onLongPress == null
              ? null
              : (_, ll) =>
                    widget.onLongPress!(GeoPoint(ll.latitude, ll.longitude)),
          compassEnabled: false,
          scrollGesturesEnabled: g,
          zoomGesturesEnabled: g,
          rotateGesturesEnabled: g,
          tiltGesturesEnabled: false,
          doubleClickZoomEnabled: g,
          attributionButtonPosition: ml.AttributionButtonPosition.bottomLeft,
        );
      },
    );
  }
}

/// Builds the MapLibre view for a scene.
MapViewBuilder mapLibreBuilder(MapProviderConfig config) =>
    (context, scene, {onLongPress}) =>
        MapLibreMapView(scene, config: config, onLongPress: onLongPress);

/// Bounds that hold every route, for the preview camera.
GeoBounds boundsOfRoutes(Iterable<PlannedRoute> routes) {
  final pts = [for (final r in routes) ...r.shape];
  if (pts.isEmpty) return const GeoBounds(12.9, 77.5, 13.0, 77.7);
  final b = GeoBounds.around(pts);
  // Keep a minimum size so a very short route isn't zoomed in to the max.
  final span = math.max(b.north - b.south, b.east - b.west);
  return span < 0.005 ? b.expand(300) : b;
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/geo.dart';
import '../../core/nav/route_progress.dart';
import '../theme.dart';
import 'map_scene.dart';

/// A plain drawing of the scene: route lines, pins and the bike. Used in
/// widget tests (where the native map can't run) and shown with a note when
/// the native map isn't available.
class SchematicMapView extends StatelessWidget {
  const SchematicMapView(this.scene, {super.key, this.onLongPress});
  final MapScene scene;
  final void Function(GeoPoint p)? onLongPress;

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final painter = _ScenePainter(scene, c);
        return GestureDetector(
          onLongPressStart: onLongPress == null
              ? null
              : (d) => onLongPress!(
                  painter.unproject(d.localPosition, box.biggest),
                ),
          child: CustomPaint(
            key: const ValueKey('schematic-map'),
            size: box.biggest,
            painter: painter,
          ),
        );
      },
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.s, this.c);
  final MapScene s;
  final RideColors c;

  GeoBounds _bounds() {
    final cam = s.camera;
    if (cam is FitCamera) return cam.bounds;
    final centre = switch (cam) {
      CenterCamera(:final center) => center,
      _ => s.bike ?? s.route?.start ?? const GeoPoint(12.97, 77.59),
    };
    return GeoBounds.around([centre]).expand(800);
  }

  Offset project(GeoPoint p, Size size) {
    final b = _bounds();
    final w = (b.east - b.west).abs() < 1e-9 ? 1e-9 : b.east - b.west;
    final h = (b.north - b.south).abs() < 1e-9 ? 1e-9 : b.north - b.south;
    final k = math.min(size.width / w, size.height / h);
    final ox = (size.width - w * k) / 2, oy = (size.height - h * k) / 2;
    return Offset(ox + (p.lng - b.west) * k, oy + (b.north - p.lat) * k);
  }

  GeoPoint unproject(Offset o, Size size) {
    final b = _bounds();
    final w = b.east - b.west, h = b.north - b.south;
    final k = math.min(size.width / w, size.height / h);
    final ox = (size.width - w * k) / 2, oy = (size.height - h * k) / 2;
    return GeoPoint(b.north - (o.dy - oy) / k, b.west + (o.dx - ox) / k);
  }

  void _line(Canvas cv, Size size, List<GeoPoint> pts, Color col, double w) {
    if (pts.length < 2) return;
    final path = Path();
    final first = project(pts.first, size);
    path.moveTo(first.dx, first.dy);
    for (final p in pts.skip(1)) {
      final o = project(p, size);
      path.lineTo(o.dx, o.dy);
    }
    cv.drawPath(
      path,
      Paint()
        ..color = col
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  void paint(Canvas cv, Size size) {
    cv.drawRect(
      Offset.zero & size,
      Paint()
        ..color = c.night ? const Color(0xFF141210) : const Color(0xFFEEE9E0),
    );
    for (final a in s.alternatives) {
      _line(cv, size, a.shape, c.alt, 6);
    }
    final r = s.route;
    if (r != null) {
      _line(cv, size, r.shape, c.routeCase, 10);
      _line(cv, size, r.shape, c.route, 6);
      if (s.doneAlongM > 0) {
        final g = RouteGeometry(r.shape);
        final done = [
          for (var i = 0; i < r.shape.length; i++)
            if (g.cumulative[i] <= s.doneAlongM) r.shape[i],
          g.pointAt(s.doneAlongM),
        ];
        _line(cv, size, done, c.routeDone, 6);
      }
    }
    for (final p in s.pins) {
      final o = project(p.point, size);
      cv.drawCircle(o, 9, Paint()..color = Colors.white);
      cv.drawCircle(
        o,
        7,
        Paint()..color = p.kind == PinKind.fuel ? c.ink : c.route,
      );
    }
    final b = s.bike;
    if (b != null) {
      final o = project(b, size);
      cv.drawCircle(o, 13, Paint()..color = Colors.white);
      cv.drawCircle(o, 10, Paint()..color = c.puck);
    }
  }

  @override
  bool shouldRepaint(covariant _ScenePainter old) => true;
}

Widget schematicMapBuilder(
  BuildContext context,
  MapScene scene, {
  void Function(GeoPoint p)? onLongPress,
}) => SchematicMapView(scene, onLongPress: onLongPress);

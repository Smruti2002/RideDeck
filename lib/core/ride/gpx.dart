import 'ride_analyzer.dart';
import 'track.dart';

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _t(DateTime t) => t.toUtc().toIso8601String();

/// GPX 1.1 for a ride: one track, a new segment after every gap, and a
/// waypoint for each stop.
String buildGpx({
  required String name,
  required List<TrackPoint> points,
  List<RideStop> stops = const [],
}) {
  final b = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln(
      '<gpx version="1.1" creator="RideDeck" '
      'xmlns="http://www.topografix.com/GPX/1/1">',
    )
    ..writeln('  <metadata><name>${_esc(name)}</name></metadata>');
  for (final s in stops) {
    final label = s.label ?? s.placeName ?? 'Stop';
    b.writeln(
      '  <wpt lat="${s.point.lat.toStringAsFixed(6)}" '
      'lon="${s.point.lng.toStringAsFixed(6)}">'
      '<time>${_t(s.start)}</time><name>${_esc(label)}</name>'
      '<desc>${s.duration.inMinutes} min</desc></wpt>',
    );
  }
  b.writeln('  <trk><name>${_esc(name)}</name>');
  var open = false;
  for (final p in points) {
    if (!open || p.gapBefore) {
      if (open) b.writeln('    </trkseg>');
      b.writeln('    <trkseg>');
      open = true;
    }
    b.write(
      '      <trkpt lat="${p.point.lat.toStringAsFixed(6)}" '
      'lon="${p.point.lng.toStringAsFixed(6)}">',
    );
    if (p.altitudeM != null) {
      b.write('<ele>${p.altitudeM!.toStringAsFixed(1)}</ele>');
    }
    b.writeln('<time>${_t(p.time)}</time></trkpt>');
  }
  if (open) b.writeln('    </trkseg>');
  b
    ..writeln('  </trk>')
    ..writeln('</gpx>');
  return b.toString();
}

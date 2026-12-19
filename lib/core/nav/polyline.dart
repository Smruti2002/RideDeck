import '../geo.dart';

/// Encoded polyline codec (Google's algorithm). Valhalla uses precision 6.
List<GeoPoint> decodePolyline(String s, {int precision = 6}) {
  final factor = _pow10(precision);
  final out = <GeoPoint>[];
  var index = 0, lat = 0, lng = 0;
  while (index < s.length) {
    for (var k = 0; k < 2; k++) {
      var shift = 0, result = 0, b = 0;
      do {
        b = s.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      final delta = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      if (k == 0) {
        lat += delta;
      } else {
        lng += delta;
      }
    }
    out.add(GeoPoint(lat / factor, lng / factor));
  }
  return out;
}

String encodePolyline(List<GeoPoint> pts, {int precision = 6}) {
  final factor = _pow10(precision);
  final sb = StringBuffer();
  var pLat = 0, pLng = 0;
  void enc(int v) {
    var x = v < 0 ? ~(v << 1) : (v << 1);
    while (x >= 0x20) {
      sb.writeCharCode((0x20 | (x & 0x1f)) + 63);
      x >>= 5;
    }
    sb.writeCharCode(x + 63);
  }

  for (final p in pts) {
    final lat = (p.lat * factor).round(), lng = (p.lng * factor).round();
    enc(lat - pLat);
    enc(lng - pLng);
    pLat = lat;
    pLng = lng;
  }
  return sb.toString();
}

double _pow10(int n) {
  var f = 1.0;
  for (var i = 0; i < n; i++) {
    f *= 10;
  }
  return f;
}

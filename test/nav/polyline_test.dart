import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/geo.dart';
import 'package:ridedeck/core/nav/polyline.dart';

void main() {
  test("decodes Google's documented example at precision 5", () {
    final pts = decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@', precision: 5);
    expect(pts, const [
      GeoPoint(38.5, -120.2),
      GeoPoint(40.7, -120.95),
      GeoPoint(43.252, -126.453),
    ]);
  });

  test('round-trips at Valhalla precision 6', () {
    const pts = [
      GeoPoint(12.971901, 77.641203),
      GeoPoint(12.979, 77.6412),
      GeoPoint(-33.865143, 151.2099),
    ];
    final back = decodePolyline(encodePolyline(pts));
    for (var i = 0; i < pts.length; i++) {
      expect(back[i].lat, closeTo(pts[i].lat, 1e-6));
      expect(back[i].lng, closeTo(pts[i].lng, 1e-6));
    }
  });
}

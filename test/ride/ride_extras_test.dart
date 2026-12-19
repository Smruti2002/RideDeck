import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/fuel/bike.dart';
import 'package:ridedeck/core/geo.dart';
import 'package:ridedeck/core/ride/destination.dart';
import 'package:ridedeck/core/ride/gpx.dart';
import 'package:ridedeck/core/ride/ride_analyzer.dart';
import 'package:ridedeck/core/ride/track.dart';

FuelEntry fill(double odo, double l, {bool full = true}) => FuelEntry(
  id: '$odo',
  date: DateTime(2026, 12, 1),
  odometerKm: odo,
  litres: l,
  fullTank: full,
);

void main() {
  group('fuel log learns km per litre', () {
    test('needs two full fills', () {
      expect(learnedKmpl([]), isNull);
      expect(learnedKmpl([fill(1000, 10)]), isNull);
    });

    test('full to full', () {
      // 400 km on 10 litres = 40 km/l.
      expect(learnedKmpl([fill(1000, 8), fill(1400, 10)]), closeTo(40, 1e-9));
    });

    test('partial fills between full ones count their litres', () {
      final log = [
        fill(1000, 8),
        fill(1200, 4, full: false),
        fill(1500, 6), // 500 km on 10 l
        fill(1800, 9), // 300 km on 9 l
      ];
      expect(learnedKmpl(log), closeTo(800 / 19, 1e-9));
    });

    test('order of entry does not matter', () {
      expect(learnedKmpl([fill(1400, 10), fill(1000, 8)]), closeTo(40, 1e-9));
    });
  });

  group('service reminders', () {
    final now = DateTime(2026, 12, 20);
    test('due by km within 10%', () {
      final r = ServiceReminder(
        id: 'a',
        name: 'Oil',
        everyKm: 3000,
        lastKm: 10000,
        lastDate: now,
      );
      expect(r.isDue(12600, now), isFalse);
      expect(r.isDue(12750, now), isTrue);
      expect(r.status(13100, now), '100 km overdue');
      r.markDone(13100, now);
      expect(r.isDue(13100, now), isFalse);
    });

    test('due by days', () {
      final r = ServiceReminder(
        id: 'b',
        name: 'Service',
        everyDays: 180,
        lastKm: 0,
        lastDate: now.subtract(const Duration(days: 175)),
      );
      expect(r.isDue(0, now), isTrue);
      expect(r.status(0, now), 'in 5 days');
    });
  });

  test('GPX has segments, elevation and stop waypoints', () {
    final t = DateTime.utc(2026, 12, 20, 6);
    final pts = [
      TrackPoint(time: t, point: const GeoPoint(12.9, 77.5), altitudeM: 900),
      TrackPoint(
        time: t.add(const Duration(seconds: 1)),
        point: const GeoPoint(12.9001, 77.5),
      ),
      TrackPoint(
        time: t.add(const Duration(minutes: 5)),
        point: const GeoPoint(12.95, 77.5),
        gapBefore: true,
      ),
    ];
    final gpx = buildGpx(
      name: 'To Nandi <Hills> & back',
      points: pts,
      stops: [
        RideStop(
          point: const GeoPoint(12.92, 77.5),
          start: t,
          end: t.add(const Duration(minutes: 12)),
          placeName: 'Tea stall',
        ),
      ],
    );
    expect('<trkseg>'.allMatches(gpx).length, 2);
    expect(gpx, contains('<ele>900.0</ele>'));
    expect(gpx, contains('<time>2026-12-20T06:00:00.000Z</time>'));
    expect(gpx, contains('Nandi &lt;Hills&gt; &amp; back'));
    expect(gpx, contains('<name>Tea stall</name><desc>12 min</desc>'));
  });

  group('destination mode', () {
    const bengaluru = GeoPoint(12.97, 77.59);
    String hhmm(DateTime t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

    test('in the afternoon the next event is sunset', () {
      // 10:00 UTC = 15:30 IST.
      final now = DateTime.utc(2026, 12, 20, 10);
      final d = DestinationInfo.compute(
        now: now,
        remainingS: 3600,
        destination: bengaluru,
      );
      expect(d.sunEvent, 'sunset');
      // Sunset in Bengaluru in December is about 18:00 IST (12:30 UTC).
      expect(d.sunAt!.hour, 12);
      expect(d.margin!.inMinutes, inInclusiveRange(80, 100));
      expect(d.describe(now, hhmm), contains('before'));
    });

    test('before dawn the next event is sunrise', () {
      final now = DateTime.utc(2026, 12, 20, 23); // 04:30 IST
      final d = DestinationInfo.compute(
        now: now,
        remainingS: 4 * 3600,
        destination: bengaluru,
      );
      expect(d.sunEvent, 'sunrise');
      expect(d.margin!.isNegative, isTrue);
      expect(d.describe(now, hhmm), contains('after'));
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/fuel/fuel_range.dart';
import 'package:ridedeck/core/geo.dart';
import 'package:ridedeck/core/nav/route_progress.dart';
import 'package:ridedeck/core/safety/checkin.dart';
import 'package:ridedeck/core/safety/places.dart';
import 'package:ridedeck/core/safety/rest_stops.dart';
import 'package:ridedeck/core/safety/sos.dart';

const home = GeoPoint(12.97, 77.59);

CorridorPlace place(
  CorridorKind k,
  double alongKm, {
  String name = '',
  Map<String, String> tags = const {},
  double offsetM = 0,
  double? area,
}) => CorridorPlace(
  id: '$k$alongKm',
  kind: k,
  name: name,
  point: offsetPoint(home, 0, alongKm * 1000),
  tags: tags,
  areaM2: area,
  alongM: alongKm * 1000,
  offsetM: offsetM,
);

void main() {
  group('check-in timer', () {
    final t0 = DateTime.utc(2026, 12, 20, 6);
    CheckIn make() => CheckIn(
      destinationName: 'Home',
      destination: home,
      start: t0,
      etaS: 3600,
    );

    test('deadline is ETA plus 30 minutes, then asks, then texts', () {
      final c = make();
      expect(c.deadline, t0.add(const Duration(minutes: 90)));
      expect(c.tick(t0.add(const Duration(minutes: 89))), CheckInAction.none);
      expect(c.tick(t0.add(const Duration(minutes: 90))), CheckInAction.ask);
      expect(
        c.tick(t0.add(const Duration(minutes: 91, seconds: 59))),
        CheckInAction.none,
      );
      expect(c.tick(t0.add(const Duration(minutes: 92))), CheckInAction.text);
      expect(c.status, CheckInStatus.alerted);
      // Only once.
      expect(c.tick(t0.add(const Duration(minutes: 99))), CheckInAction.none);
    });

    test('a lunch stop pushes the deadline back', () {
      final c = make()..pushBack(const Duration(minutes: 45));
      expect(c.tick(t0.add(const Duration(minutes: 100))), CheckInAction.none);
      expect(c.deadline, t0.add(const Duration(minutes: 135)));
    });

    test('"Are you OK?" answered by extending sends nothing', () {
      final c = make();
      c.tick(t0.add(const Duration(minutes: 90)));
      c.extend(
        const Duration(minutes: 15),
        t0.add(const Duration(minutes: 91)),
      );
      expect(c.status, CheckInStatus.running);
      expect(c.tick(t0.add(const Duration(minutes: 100))), CheckInAction.none);
      expect(c.deadline, t0.add(const Duration(minutes: 106)));
    });

    test('ending near the destination is safe; far away it keeps running', () {
      final far = make();
      expect(far.endRideAt(offsetPoint(home, 90, 1000)), isFalse);
      expect(far.active, isTrue);
      final near = make();
      expect(near.endRideAt(offsetPoint(home, 90, 250)), isTrue);
      expect(near.status, CheckInStatus.safe);
      expect(near.tick(t0.add(const Duration(hours: 5))), CheckInAction.none);
    });

    test('survives a restart', () {
      final c = make()..pushBack(const Duration(minutes: 10));
      final again = CheckIn.fromJson(c.toJson());
      expect(again.deadline, c.deadline);
      expect(again.destinationName, 'Home');
    });
  });

  group('SOS', () {
    test('texts carry a map link and the time', () {
      final t = DateTime(2026, 12, 20, 14, 32);
      final s = SosText.checkIn('Rahul', 'Home', home, t);
      expect(s, contains('https://maps.google.com/?q=12.97000,77.59000'));
      expect(s, contains('14:32'));
      expect(SosText.crash('Rahul', null, t), contains('Location unknown'));
    });

    test('one burst per 10 minutes, updates every 5 for 30', () {
      final s = SosSchedule();
      final t = DateTime.utc(2026, 12, 20, 6);
      expect(s.start(t), isTrue);
      expect(s.start(t.add(const Duration(minutes: 9))), isFalse);
      expect(s.updateDue(t.add(const Duration(minutes: 4))), isFalse);
      expect(s.updateDue(t.add(const Duration(minutes: 5))), isTrue);
      var sent = 1;
      for (var m = 6; m <= 40; m++) {
        if (s.updateDue(t.add(Duration(minutes: m)))) sent++;
      }
      expect(sent, 6, reason: 'at 5, 10, 15, 20, 25 and 30 minutes');
      expect(s.active, isFalse);
      expect(s.start(t.add(const Duration(minutes: 41))), isTrue);
    });
  });

  group('fuel range', () {
    test('tank tracks fills, riding and "about half"', () {
      final t = FuelTank(tankL: 12);
      expect(t.rangeKm(35), isNull);
      t.fill(10, full: true);
      expect(t.leftL, 12);
      t.ride(70, 35); // 2 litres
      expect(t.leftL, closeTo(10, 1e-9));
      expect(t.rangeKm(35), closeTo(10 * 35 * 0.9, 1e-9));
      t.setFraction(0.5);
      expect(t.leftL, 6);
      t.fill(3, full: false);
      expect(t.leftL, 9);
    });

    test(
      'warns when the pump after the next is beyond range (SDD example)',
      () {
        final places = [
          place(CorridorKind.fuel, 12, name: 'Tandi'),
          place(CorridorKind.fuel, 352, name: 'Pang'),
        ];
        final r = checkRange(
          rangeKm: 210,
          placesAlong: places,
          riderAlongM: 0,
          routeLengthM: 480000,
        );
        expect(r.nextPump!.name, 'Tandi');
        expect(
          r.warning,
          'Next pump after Tandi is 340 km away; range about 210 km. '
          'Fill up at Tandi (12 km).',
        );
        expect(r.level, RangeLevel.ok);
      },
    );

    test('red when the next pump is out of range, amber under 50 km', () {
      final places = [place(CorridorKind.fuel, 80)];
      final red = checkRange(rangeKm: 60, placesAlong: places, riderAlongM: 0);
      expect(red.level, RangeLevel.beyond);
      final amber = checkRange(
        rangeKm: 45,
        placesAlong: [
          place(CorridorKind.fuel, 10),
          place(CorridorKind.fuel, 30),
        ],
        riderAlongM: 0,
      );
      expect(amber.level, RangeLevel.low);
      expect(amber.warning, contains('45 km'));
    });

    test('pumps behind or more than 500 m off the line are ignored', () {
      final r = checkRange(
        rangeKm: 300,
        placesAlong: [
          place(CorridorKind.fuel, 5),
          place(CorridorKind.fuel, 20, offsetM: 900),
          place(CorridorKind.fuel, 40),
        ],
        riderAlongM: 10000,
      );
      expect(r.nextPumpKm, closeTo(30, 1e-9));
      expect(r.warning, isNull);
    });

    test('sparse pump data is flagged', () {
      final r = checkRange(
        rangeKm: 300,
        placesAlong: [place(CorridorKind.fuel, 10)],
        riderAlongM: 0,
        routeLengthM: 400000,
      );
      expect(r.sparseData, isTrue);
    });
  });

  group('rest stops', () {
    test('scores follow the SDD table', () {
      final plaza = scoreStop(
        place(
          CorridorKind.services,
          10,
          tags: {
            'toilets': 'yes',
            'toilets:access': 'yes',
            'brand': 'Haldiram',
          },
          area: 900,
        ),
        const [],
      )!;
      expect(plaza.score, 3 + 3 + 1 + 2 + 1);
      expect(plaza.washroom, Washroom.confirmed);

      final dhaba = scoreStop(place(CorridorKind.food, 10), const [])!;
      expect(dhaba.score, 0);
      expect(dhaba.washroom, Washroom.unknown);

      final nearToilet = scoreStop(place(CorridorKind.food, 10), [
        place(CorridorKind.toilets, 10.05),
      ])!;
      expect(nearToilet.washroom, Washroom.confirmed);

      expect(
        scoreStop(place(CorridorKind.food, 10, tags: {'toilets': 'no'}), []),
        isNull,
      );
      expect(
        scoreStop(place(CorridorKind.food, 1), [], openAtArrival: false),
        isNull,
      );
    });

    test('keeps the best one or two in every stretch', () {
      final along = [
        for (var km = 1.0; km < 100; km += 4)
          place(CorridorKind.food, km, tags: {'brand': 'X'}),
        place(CorridorKind.services, 50, tags: {'toilets': 'yes'}),
      ];
      final kept = pickRestStops(along, minScore: 2);
      expect(kept.length, lessThanOrEqualTo(6));
      expect(kept.any((s) => s.place.kind == CorridorKind.services), isTrue);
    });

    test('Food + WC picks a confirmed stop ahead within a 5 min detour', () {
      final stops = [
        RestStop(place(CorridorKind.services, 5), 9, Washroom.confirmed),
        RestStop(
          place(CorridorKind.food, 20, offsetM: 1500),
          9,
          Washroom.confirmed,
        ),
        RestStop(place(CorridorKind.food, 25), 5, Washroom.likely),
        RestStop(place(CorridorKind.food, 30), 1, Washroom.unknown),
      ];
      final p = pickFoodStop(stops, 10000);
      expect(p.stop!.alongM, 25000, reason: 'behind and far detours skipped');
      expect(p.aheadM, 15000);
      expect(p.note, isNull);
    });

    test('with nothing good it says so and offers a pump with toilets', () {
      final stops = [
        RestStop(
          place(CorridorKind.fuel, 30, tags: {'toilets': 'yes'}),
          3,
          Washroom.confirmed,
        ),
      ];
      final none = pickFoodStop(stops, 0, lookAheadM: 20000);
      expect(none.note, 'No confirmed WC for 20 km');
      expect(none.stop!.place.kind, CorridorKind.fuel);
    });
  });

  test('places are put along the route and far ones dropped', () {
    final line = [home, offsetPoint(home, 0, 10000)];
    final g = RouteGeometry(line);
    final ps = placeAlong([
      CorridorPlace(
        id: 'a',
        kind: CorridorKind.fuel,
        name: '',
        point: offsetPoint(offsetPoint(home, 0, 6000), 90, 300),
      ),
      CorridorPlace(
        id: 'b',
        kind: CorridorKind.hospital,
        name: '',
        point: offsetPoint(home, 90, 5000),
      ),
      CorridorPlace(
        id: 'c',
        kind: CorridorKind.police,
        name: '',
        point: offsetPoint(home, 0, 2000),
      ),
    ], g);
    expect(ps.map((p) => p.id), ['c', 'a']);
    expect(ps[1].alongM, closeTo(6000, 20));
    expect(ps[1].offsetM, closeTo(300, 10));
    expect(ps[1].displayName, 'Fuel pump');
    final back = CorridorPlace.fromJson(ps[1].toJson())!;
    expect(back.alongM, ps[1].alongM);
  });
}

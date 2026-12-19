import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ridedeck/core/fix.dart';
import 'package:ridedeck/core/geo.dart';
import 'package:ridedeck/core/ride/track.dart';
import 'package:ridedeck/dev/fixture_route.dart';
import 'package:ridedeck/services/ride/ride_store.dart';
import 'package:ridedeck/state/garage_state.dart';
import 'package:ridedeck/state/ride_state.dart';
import 'package:ridedeck/ui/garage_screen.dart';
import 'package:ridedeck/ui/home_screen.dart';
import 'package:ridedeck/ui/rides_screen.dart';

import 'harness.dart';
import 'm1b_screens_test.dart' show planAndStart;

RideController ridesOf(WidgetTester tester) =>
    tester.element(find.byType(MaterialApp)).read<RideController>();

GarageState garageOf(WidgetTester tester) =>
    tester.element(find.byType(MaterialApp)).read<GarageState>();

/// Holds "Hold to end ride" for its full second.
Future<void> holdToEnd(WidgetTester tester) async {
  final g = await tester.startGesture(
    tester.getCenter(find.text('Hold to end ride')),
  );
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await g.up();
  await settle(tester, 5);
}

Future<void> feed(WidgetTester tester, Harness h, Iterable<Fix> fixes) async {
  for (final f in fixes) {
    h.fix(f);
  }
  await tester.pump();
}

void main() {
  testWidgets('just ride records, ends with a summary and lands in history', (
    tester,
  ) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    final ride = FixtureRoute.ride();
    h.fix(ride.first);
    await tester.pumpWidget(h.app());
    await settle(tester, 3);
    await tester.tap(find.byKey(const ValueKey('just-ride')));
    await settle(tester, 5);
    expect(ridesOf(tester).recording, isTrue);
    expect(find.text('REC'), findsOneWidget);
    expect(h.dash.recording, isTrue, reason: 'foreground service on');

    await feed(tester, h, ride);
    await holdToEnd(tester);
    expect(h.dash.recording, isFalse);
    expect(find.text('Ride saved'), findsOneWidget);
    final saved = (await h.rideStore.rides()).single;
    // The fixture route is about 2.9 km of road.
    final routeM = FixtureRoute.route().distanceM;
    expect(saved.stats.distanceM, closeTo(routeM, routeM * 0.01));
    expect(
      find.textContaining('${km(saved.stats.distanceM)} km'),
      findsWidgets,
    );
    expect(find.byKey(const ValueKey('replay-slider')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Parking spot saved at the end point, odometer moved.
    expect(garageOf(tester).parking, isNotNull);
    await tester.pageBack();
    await settle(tester, 3);
    expect(find.byKey(const ValueKey('parking-row')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('open-rides')));
    await settle(tester, 5);
    expect(find.byKey(ValueKey('ride-${saved.id}')), findsOneWidget);
  });

  testWidgets('a route ride is titled with its destination', (tester) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    await planAndStart(tester, h);
    expect(ridesOf(tester).recording, isTrue);
    await feed(tester, h, FixtureRoute.ride());
    await settle(tester, 2);
    expect(find.text("You've arrived"), findsOneWidget);
    await tester.tap(find.text('End ride'));
    await settle(tester, 5);
    expect(find.text('Ride saved'), findsOneWidget);
    final r = (await h.rideStore.rides()).single;
    expect(r.title, 'To ${FixtureRoute.destinationName}');
    expect(r.destination, isNotNull);
  });

  testWidgets('REC chip pauses and resumes recording', (tester) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    h.fix(FixtureRoute.ride().first);
    await tester.pumpWidget(h.app());
    await settle(tester, 3);
    await tester.tap(find.byKey(const ValueKey('just-ride')));
    await settle(tester, 5);
    await tester.tap(find.byKey(const ValueKey('rec-chip')));
    await settle(tester, 3);
    expect(ridesOf(tester).paused, isTrue);
    expect(find.text('PAUSED'), findsOneWidget);
    expect(h.dash.recording, isFalse);
    await tester.tap(find.byKey(const ValueKey('rec-chip')));
    await settle(tester, 3);
    expect(ridesOf(tester).recording, isTrue);
  });

  testWidgets('a ride left open offers "Tap to resume your ride"', (
    tester,
  ) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    final fixes = FixtureRoute.ride().take(120).toList();
    final open = RideRecord(id: 'left-open', start: fixes.first.time);
    await h.rideStore.saveRide(open);
    await h.rideStore.addPoints(open.id, [
      for (final f in fixes) TrackPoint.fromFix(f),
    ]);
    h.fix(fixes.last);
    await tester.pumpWidget(h.app());
    await settle(tester, 3);
    expect(find.text('Tap to resume your ride'), findsOneWidget);
    await tester.tap(find.text('Resume'));
    await settle(tester, 5);
    final rides = ridesOf(tester);
    expect(rides.recording, isTrue);
    expect(rides.current!.id, 'left-open');
    expect(rides.stats!.distanceM, greaterThan(500));
  });

  testWidgets('fuel log learns km/l after two full fills', (tester) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    await tester.pumpWidget(h.app(home: const GarageScreen()));
    await settle(tester, 3);
    expect(find.textContaining('Using 35 km/l'), findsOneWidget);

    Future<void> fill(String odo, String litres) async {
      await tester.tap(find.byKey(const ValueKey('add-fuel')));
      await settle(tester, 5);
      await tester.enterText(find.byKey(const ValueKey('form-field-0')), odo);
      await tester.enterText(
        find.byKey(const ValueKey('form-field-1')),
        litres,
      );
      await tester.tap(find.byKey(const ValueKey('form-save')));
      await settle(tester, 12);
    }

    await fill('10000', '9');
    await fill('10420', '10');
    expect(find.textContaining('Your bike does 42.0 km/l'), findsOneWidget);
    expect(garageOf(tester).bike.odometerKm, 10420);
  });

  for (final size in phoneSizes) {
    testWidgets('history, ride and garage screens fit $size', (tester) async {
      await setSize(tester, size);
      final h = Harness();
      final ride = FixtureRoute.ride();
      final r = RideRecord(
        id: 'r1',
        start: ride.first.time,
        end: ride.last.time,
        status: RideStatus.done,
        destinationName: 'A rather long destination name for the title',
      );
      await h.rideStore.saveRide(r);
      await h.rideStore.addPoints('r1', [
        for (final f in ride) TrackPoint.fromFix(f),
      ]);
      await tester.pumpWidget(h.app());
      await settle(tester, 3);
      await tester.tap(find.byKey(const ValueKey('open-rides')));
      await settle(tester, 5);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('ride-r1')));
      await settle(tester, 5);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('replay-slider')), findsOneWidget);
      await tester.drag(
        find.byKey(const ValueKey('replay-slider')),
        const Offset(-60, 0),
      );
      await settle(tester, 2);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(h.app(home: const GarageScreen()));
      await settle(tester, 3);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(h.app(home: const HomeScreen()));
      await settle(tester, 3);
      expect(tester.takeException(), isNull);
    });
  }

  test('parking walk link opens Google Maps walking directions', () {
    final u = ParkingRow.walkUri(const GeoPoint(12.9, 77.6));
    expect(u.queryParameters['travelmode'], 'walking');
    expect(u.queryParameters['destination'], '12.9,77.6');
  });
}

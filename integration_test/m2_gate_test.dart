// M2 gate tests for the Android Studio emulator (ride capture).
//
//   tool/emulator_gate.sh m2
//
// 1. Simulated ride (testing layer 2): the fixture route's fixes go through
//    the real app and the real SQLite database; the saved ride's distance
//    must be within 1% of the route's length, it must survive the app being
//    "killed" mid-ride (Tap to resume), and its GPX must hold every point.
// 2. Screen off: the emulator's own GPS replays the fixture route (the
//    script sends `geo fix` once a second) while the app records in its
//    foreground service; the script turns the screen off for 90 s. Points
//    must keep arriving with the screen off.
//
// Lines starting with "RIDEDECK_GATE:" are instructions for the script.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:ridedeck/core/fix.dart';
import 'package:ridedeck/core/geo.dart';
import 'package:ridedeck/core/ride/gpx.dart';
import 'package:ridedeck/dev/fixture_route.dart';
import 'package:ridedeck/dev/fixture_services.dart';
import 'package:ridedeck/main.dart';
import 'package:ridedeck/services/map/maplibre_offline.dart';
import 'package:ridedeck/services/map/network.dart';
import 'package:ridedeck/services/map/place_store.dart';
import 'package:ridedeck/services/map/provider_config.dart';
import 'package:ridedeck/services/ride/ride_store.dart';
import 'package:ridedeck/state/dashboard_state.dart';
import 'package:ridedeck/state/ride_state.dart';
import 'package:ridedeck/ui/map/maplibre_map_view.dart';

void gate(String line) => debugPrint('RIDEDECK_GATE: $line');

Future<void> run(WidgetTester tester, Duration d) async {
  final end = DateTime.now().add(d);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> waitFor(
  WidgetTester tester,
  bool Function() done, {
  Duration timeout = const Duration(seconds: 30),
  String what = 'condition',
}) async {
  final end = DateTime.now().add(timeout);
  while (!done()) {
    if (DateTime.now().isAfter(end)) fail('Timed out waiting for $what');
    await tester.pump(const Duration(milliseconds: 200));
  }
}

RideController ridesOf(WidgetTester tester) =>
    tester.element(find.byType(MaterialApp)).read<RideController>();

Widget appFor(DashboardState dash, RideStore rides, {bool live = false}) =>
    RideDeckRoot(
      dashboard: dash,
      store: MemoryPlaceStore(),
      rideStore: rides,
      search: FixtureSearchService(),
      routing: FixtureRoutingService(),
      engine: MapLibreOfflineEngine(),
      network: ConnectivityNetwork(),
      mapBuilder: mapLibreBuilder(MapProviderConfig.defaults),
      startDashboard: live,
    );

Future<void> holdToEnd(WidgetTester tester) async {
  final g = await tester.startGesture(
    tester.getCenter(find.text('Hold to end ride')),
  );
  await run(tester, const Duration(milliseconds: 1300));
  await g.up();
  await run(tester, const Duration(seconds: 2));
}

/// Length of the fixture ride from the fix nearest [from] to the end.
double rideLengthFrom(List<Fix> ride, GeoPoint from) {
  var best = 0;
  for (var i = 0; i < ride.length; i++) {
    if (distanceM(ride[i].point, from) < distanceM(ride[best].point, from)) {
      best = i;
    }
  }
  var d = 0.0;
  for (var i = best + 1; i < ride.length; i++) {
    d += distanceM(ride[i - 1].point, ride[i].point);
  }
  return d;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  setUpAll(mapEngineSetup);

  testWidgets('simulated ride: distance within 1%, resume after kill, GPX', (
    tester,
  ) async {
    final gps = StreamController<Fix>.broadcast();
    final dash = DashboardState(positionOverride: gps.stream);
    final store = await SqliteRideStore.open(name: 'gate_m2_sim.db');
    for (final r in await store.rides()) {
      await store.deleteRide(r.id);
    }
    final ride = FixtureRoute.ride();
    dash.onFix(ride.first);
    await tester.pumpWidget(appFor(dash, store));
    await run(tester, const Duration(seconds: 2));
    await tester.tap(find.byKey(const ValueKey('just-ride')));
    await run(tester, const Duration(seconds: 2));
    final rides = ridesOf(tester);
    expect(rides.recording, isTrue);
    gate('screenshot m2_just_ride_rec');

    // First half, then the app "dies": a fresh controller on the same
    // database must offer the ride back with its distance so far.
    final half = ride.length ~/ 2;
    for (final f in ride.take(half)) {
      dash.onFix(f);
      await tester.pump(const Duration(milliseconds: 20));
    }
    await rides.pause();
    await rides.resume();
    final after = RideController(store: store, fixes: const Stream.empty());
    await after.load();
    expect(after.resumable, isNotNull, reason: 'no "Tap to resume"');
    await after.closeUnfinished();
    final reopened = await store.ride(rides.current!.id);
    expect(reopened!.stats.distanceM, greaterThan(1000));
    // Mark it open again and keep riding with the live controller.
    reopened.status = RideStatus.recording;
    await store.saveRide(reopened);

    for (final f in ride.skip(half)) {
      dash.onFix(f);
      await tester.pump(const Duration(milliseconds: 20));
    }
    gate('screenshot m2_just_ride_end');
    await holdToEnd(tester);
    expect(find.text('Ride saved'), findsOneWidget);
    await run(tester, const Duration(seconds: 3));
    gate('screenshot m2_summary');

    final saved = (await store.rides()).first;
    final want = rideLengthFrom(ride, ride.first.point);
    debugPrint(
      'M2 gate: recorded ${saved.stats.distanceM.toStringAsFixed(1)} m, '
      'track ${want.toStringAsFixed(1)} m',
    );
    expect(saved.stats.distanceM, closeTo(want, want * 0.01));
    final pts = await store.points(saved.id);
    expect(pts.length, greaterThan(ride.length - 5));
    final gpx = buildGpx(name: saved.title, points: pts, stops: saved.stops);
    expect('<trkpt'.allMatches(gpx).length, pts.length);

    await tester.tap(find.byKey(const ValueKey('replay-slider')));
    await run(tester, const Duration(seconds: 2));
    gate('screenshot m2_replay');
  });

  testWidgets('real GPS keeps recording with the screen off', (tester) async {
    gate('grant-location');
    await Future<void>.delayed(const Duration(seconds: 8));
    final store = await SqliteRideStore.open(name: 'gate_m2_bg.db');
    for (final r in await store.rides()) {
      await store.deleteRide(r.id);
    }
    final dash = DashboardState();
    await tester.pumpWidget(appFor(dash, store, live: true));
    await waitFor(
      tester,
      () => dash.gps == GpsStatus.ok,
      what: 'location permission',
    );
    final ride = FixtureRoute.ride();
    gate('replay-start test_data/gpx/fixture_on_route.gpx');
    await waitFor(
      tester,
      () =>
          dash.lastFix != null &&
          distanceM(dash.lastFix!.point, ride.first.point) < 300,
      timeout: const Duration(seconds: 40),
      what: 'the emulator GPS to start the route',
    );
    await tester.tap(find.byKey(const ValueKey('just-ride')));
    await run(tester, const Duration(seconds: 2));
    final rides = ridesOf(tester);
    expect(rides.recording, isTrue);
    expect(dash.recording, isTrue, reason: 'foreground service not asked');
    await run(tester, const Duration(seconds: 20));

    gate('screen-off');
    final offAt = DateTime.now();
    // No frames are pumped while the screen is off; only the foreground
    // service and the Dart isolate keep running.
    await Future<void>.delayed(const Duration(seconds: 90));
    final onAt = DateTime.now();
    gate('screen-on');
    await run(tester, const Duration(seconds: 5));

    await waitFor(
      tester,
      () =>
          dash.lastFix != null &&
          distanceM(dash.lastFix!.point, ride.last.point) < 30,
      // 929 points at one a second is about 15.5 min from the replay start.
      timeout: const Duration(minutes: 16),
      what: 'the GPS replay to reach the end of the route',
    );
    await run(tester, const Duration(seconds: 3));
    final r = (await rides.end())!;
    final pts = await store.points(r.id);
    final dark = pts.where(
      (p) =>
          p.time.isAfter(offAt.add(const Duration(seconds: 5))) &&
          p.time.isBefore(onAt.subtract(const Duration(seconds: 5))),
    );
    debugPrint(
      'M2 gate: ${pts.length} points, ${dark.length} with the screen off, '
      '${r.stats.distanceM.toStringAsFixed(0)} m',
    );
    // About one a second for the 80 s in the middle of the dark spell.
    expect(dark.length, greaterThan(60), reason: 'GPS stopped with screen off');
    final want = rideLengthFrom(ride, pts.first.point);
    expect(r.stats.distanceM, closeTo(want, want * 0.03));
  }, timeout: const Timeout(Duration(minutes: 25)));
}

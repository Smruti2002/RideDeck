import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/fix.dart';
import 'package:ridedeck/core/geo.dart';
import 'package:ridedeck/core/nav/route.dart';
import 'package:ridedeck/core/nav/route_progress.dart';
import 'package:ridedeck/dev/fixture_route.dart';
import 'package:ridedeck/dev/fixture_services.dart';
import 'package:ridedeck/services/map/place_store.dart';
import 'package:ridedeck/services/map/trip_pack.dart';
import 'package:ridedeck/services/map/trip_pack_manager.dart';
import 'package:ridedeck/state/navigation_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes.dart';

void main() {
  late StreamController<Fix> fixes;
  late FixtureRoutingService routing;
  late FixtureSearchService search;
  late NavigationController nav;
  late MemoryPlaceStore store;
  late List<String> spoken;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    fixes = StreamController<Fix>.broadcast(sync: true);
    routing = FixtureRoutingService();
    search = FixtureSearchService();
    store = MemoryPlaceStore();
    spoken = [];
    final packs = TripPackManager(
      store: store,
      engine: FakeOfflineEngine(),
      network: FixedNetwork(),
    );
    await packs.load();
    nav = NavigationController(
      search: search,
      routing: routing,
      store: store,
      packs: packs,
      fixes: fixes.stream,
      profile: () => RouteProfile.motorcycle,
      speak: (t) async => spoken.add(t),
    );
    await nav.load();
  });

  final ride = FixtureRoute.ride();

  Future<void> planAndStart() async {
    fixes.add(ride.first);
    expect(await nav.plan(FixtureRoute.destination), isTrue);
    nav.start();
  }

  test('planning saves the trip and its three styles', () async {
    await planAndStart();
    expect(nav.trip!.routes.keys, RouteStyle.values);
    expect((await store.trips()).single.id, nav.trip!.id);
    expect((await store.recents()).single.name, FixtureRoute.destinationName);
  });

  test('no GPS yet: planning waits', () async {
    expect(await nav.plan(FixtureRoute.destination), isFalse);
    expect(nav.planError, 'Waiting for GPS');
  });

  test('offline planning says so', () async {
    fixes.add(ride.first);
    routing.online = false;
    expect(await nav.plan(FixtureRoute.destination), isFalse);
    expect(nav.planError, 'No connection');
  });

  test('riding the route updates the banner and arrives', () async {
    await planAndStart();
    for (final f in ride) {
      fixes.add(f);
    }
    expect(nav.arrived, isTrue);
    expect(nav.askReroute, isFalse);
  });

  test('leaving the route asks "New route?" after 10 s, spoken too', () async {
    await planAndStart();
    final off = FixtureRoute.ride(leaveAtCorner: 2);
    DateTime? leftAt;
    final corner = FixtureRoute.corners[2].$1;
    for (final f in off) {
      fixes.add(f);
      final away = nav.snapshot!.fix.offsetM;
      if (away > 50) leftAt ??= f.time;
      if (leftAt != null && f.time.difference(leftAt).inSeconds < 10) {
        expect(nav.askReroute, isFalse, reason: 'too early at ${f.time}');
      }
      if (nav.askReroute) break;
    }
    expect(nav.askReroute, isTrue);
    expect(spoken, ['Off route. New route?']);
    expect(distanceM(nav.lastFix!.point, corner), greaterThan(50));
    // "Yes, reroute" fetches a new route from here.
    final before = routing.calls;
    await nav.reroute();
    expect(routing.calls, before + 1);
    expect(nav.askReroute, isFalse);
    expect(distanceM(nav.route!.start, nav.lastFix!.point), lessThan(1));
    // A second reroute right away is held back (once every 30 s).
    await nav.reroute();
    expect(routing.calls, before + 1);
  });

  test('"Keep my way" closes the prompt', () async {
    await planAndStart();
    for (final f in FixtureRoute.ride(leaveAtCorner: 2)) {
      fixes.add(f);
      if (nav.askReroute) break;
    }
    nav.declineReroute();
    expect(nav.askReroute, isFalse);
  });

  test('automatic rerouting when the rider chose it', () async {
    await nav.setAutoReroute(true);
    await planAndStart();
    final before = routing.calls;
    for (final f in FixtureRoute.ride(leaveAtCorner: 2)) {
      fixes.add(f);
      if (routing.calls > before) break;
    }
    expect(routing.calls, before + 1);
    expect(nav.askReroute, isFalse);
  });

  test('no signal off the route: points back to the line', () async {
    await planAndStart();
    for (final f in FixtureRoute.ride(leaveAtCorner: 2)) {
      fixes.add(f);
      if (nav.askReroute) break;
    }
    routing.online = false;
    await nav.reroute();
    expect(nav.rerouteError, contains('No signal'));
    expect(nav.backToRoute!.distanceM, greaterThan(50));
  });

  test(
    'fuel: picks the pump ahead on the route; one tap adds, tap undoes',
    () async {
      await planAndStart();
      await nav.refreshFuel();
      expect(nav.fuel!.place.name, 'Indian Oil');
      expect(nav.fuel!.onRoute, isTrue);
      final original = nav.route;
      await nav.toggleFuelStop();
      expect(nav.fuelStopSet, isTrue);
      expect(routing.lastVia.single, FixtureSearchService.pump.point);
      expect(identical(nav.route, original), isFalse);
      // Undo within 6 s restores the original route.
      await nav.toggleFuelStop();
      expect(nav.fuelStopSet, isFalse);
      expect(identical(nav.route, original), isTrue);
    },
  );

  test('pumps behind the rider are never picked', () {
    final r = FixtureRoute.route();
    final f = NavigationController.pickPump;
    final follower = RouteFollower(r);
    // Rider past the pump (it sits between corners 2 and 3).
    final at = Fix(
      point: FixtureRoute.corners[3].$1,
      time: DateTime.now(),
      speedMs: 8,
      headingDeg: 45,
    );
    final snap = follower.update(at.point);
    expect(f([FixtureSearchService.pump], at, follower, snap), isNull);
  });

  test('saved trips open offline', () async {
    await planAndStart();
    final id = nav.trip!.id;
    nav.end();
    routing.online = false;
    final again = (await store.trips()).single;
    nav.open(again);
    nav.start();
    expect(nav.trip!.id, id);
    fixes.add(ride[50]);
    expect(nav.snapshot, isNotNull);
  });
}

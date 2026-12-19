// M1b gate tests for the Android Studio emulator.
//
// Run all of them with the helper, which also switches flight mode on and
// off when the test asks:
//
//   tool/emulator_gate.sh
//
// or by hand (you then switch flight mode yourself when the log says so):
//
//   flutter test integration_test/m1b_gate_test.dart -d emulator-5554
//
// They use the real MapLibre map, real offline downloads from OpenFreeMap
// and real network detection. GPS is simulated: the test feeds the fixture
// route's fixes (lib/dev/fixture_route.dart) to the app, one per GPS second.
// Search and routing use the fixture services, so no proxy or keys are
// needed. The proxy has its own tests in functions/.
//
// Lines starting with "RIDEDECK_GATE:" are instructions for the helper
// script (flight mode, screenshots).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:provider/provider.dart';
import 'package:ridedeck/core/fix.dart';
import 'package:ridedeck/dev/fixture_route.dart';
import 'package:ridedeck/dev/fixture_services.dart';
import 'package:ridedeck/main.dart';
import 'package:ridedeck/services/map/maplibre_offline.dart';
import 'package:ridedeck/services/map/network.dart';
import 'package:ridedeck/services/map/place_store.dart';
import 'package:ridedeck/services/map/provider_config.dart';
import 'package:ridedeck/services/map/trip_pack_manager.dart';
import 'package:ridedeck/services/ride/ride_store.dart';
import 'package:ridedeck/state/dashboard_state.dart';
import 'package:ridedeck/state/navigation_state.dart';
import 'package:ridedeck/ui/map/maplibre_map_view.dart';
import 'package:ridedeck/ui/riding_screen.dart';

/// One app instance with simulated GPS.
class Gate {
  Gate() {
    dash = DashboardState(positionOverride: _gps.stream);
  }

  final _gps = StreamController<Fix>.broadcast();
  late final DashboardState dash;
  final store = MemoryPlaceStore();
  final routing = FixtureRoutingService();
  final search = FixtureSearchService();
  final net = ConnectivityNetwork();

  Widget app() => RideDeckRoot(
    dashboard: dash,
    store: store,
    rideStore: MemoryRideStore(),
    search: search,
    routing: routing,
    engine: MapLibreOfflineEngine(),
    network: net,
    mapBuilder: mapLibreBuilder(MapProviderConfig.defaults),
  );

  /// Feeds one GPS fix, as the phone's GPS would.
  void fix(Fix f) => dash.onFix(f);

  /// The proxy can't be reached (flight mode, or no signal).
  set proxyOnline(bool v) {
    routing.online = v;
    search.online = v;
  }
}

void gate(String line) => debugPrint('RIDEDECK_GATE: $line');

/// Pumps frames for [d] in real time (the map animates forever, so
/// pumpAndSettle would never return).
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
    await tester.pump(const Duration(milliseconds: 100));
  }
}

NavigationController navOf(WidgetTester tester) =>
    Provider.of<NavigationController>(
      tester.element(find.byType(MaterialApp)),
      listen: false,
    );

TripPackManager packsOf(WidgetTester tester) => Provider.of<TripPackManager>(
  tester.element(find.byType(MaterialApp)),
  listen: false,
);

/// Home → Search → pick the fixture destination → Route preview.
Future<void> planFixture(WidgetTester tester, Gate g) async {
  g.fix(FixtureRoute.ride().first);
  await tester.pumpWidget(g.app());
  await run(tester, const Duration(seconds: 2));
  await tester.tap(find.byKey(const ValueKey('where-to')));
  await run(tester, const Duration(seconds: 1));
  await tester.enterText(find.byKey(const ValueKey('search-field')), 'hennur');
  await run(tester, const Duration(seconds: 1));
  await tester.tap(find.text(FixtureRoute.destinationName).first);
  await run(tester, const Duration(seconds: 2));
  expect(find.text('Fastest'), findsOneWidget);
}

/// Rides the fixture route and returns every banner line shown, in order.
Future<List<String>> rideAndReadBanners(
  WidgetTester tester,
  Gate g, {
  Duration perFix = const Duration(milliseconds: 30),
}) async {
  final seen = <String>[];
  for (final f in FixtureRoute.ride()) {
    g.fix(f);
    await tester.pump(perFix);
    final t = find.byKey(const ValueKey('turn-text'));
    if (t.evaluate().isEmpty) continue;
    final text = tester.widget<Text>(t).data!;
    if (seen.isEmpty || seen.last != text) seen.add(text);
  }
  return seen;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  setUpAll(() async {
    await mapEngineSetup();
  });

  testWidgets('route preview shows Fastest, Fun and Simple', (tester) async {
    final g = Gate();
    await planFixture(tester, g);
    for (final s in ['Fastest', 'Fun', 'Simple']) {
      expect(find.text(s), findsOneWidget);
    }
    gate('screenshot route_preview');
    await run(tester, const Duration(seconds: 2));
  });

  testWidgets('next-turn banner is right at every turn (mock GPS route)', (
    tester,
  ) async {
    final g = Gate();
    await planFixture(tester, g);
    await tester.tap(find.byKey(const ValueKey('start-ride')));
    await run(tester, const Duration(seconds: 1));
    if (find.text('Start anyway').evaluate().isNotEmpty) {
      await tester.tap(find.text('Start anyway'));
      await run(tester, const Duration(seconds: 1));
    }
    expect(find.byType(RidingScreen), findsOneWidget);
    gate('screenshot riding_start');
    final seen = await rideAndReadBanners(tester, g);
    expect(seen, FixtureRoute.expectedBanners);
    await run(tester, const Duration(seconds: 1));
    expect(find.text("You've arrived"), findsOneWidget);
  });

  testWidgets('off route for 10 s asks "New route?" and reroutes', (
    tester,
  ) async {
    final g = Gate();
    await planFixture(tester, g);
    await tester.tap(find.byKey(const ValueKey('start-ride')));
    await run(tester, const Duration(seconds: 1));
    if (find.text('Start anyway').evaluate().isNotEmpty) {
      await tester.tap(find.text('Start anyway'));
      await run(tester, const Duration(seconds: 1));
    }
    final nav = navOf(tester);
    DateTime? firstOff;
    DateTime? asked;
    for (final f in FixtureRoute.ride(leaveAtCorner: 2)) {
      g.fix(f);
      await tester.pump(const Duration(milliseconds: 30));
      final off = nav.snapshot?.fix.offsetM ?? 0;
      if (off > 50 && firstOff == null) firstOff = f.time;
      if (nav.askReroute) {
        asked = f.time;
        break;
      }
    }
    expect(asked, isNotNull, reason: 'never asked');
    final held = asked!.difference(firstOff!).inSeconds;
    expect(held, inInclusiveRange(9, 12), reason: 'asked after $held s');
    await run(tester, const Duration(milliseconds: 500));
    expect(find.text('Off route. New route?'), findsOneWidget);
    gate('screenshot off_route');
    await tester.tap(find.text('Yes, reroute'));
    await run(tester, const Duration(seconds: 1));
    expect(g.routing.calls, 2);
    expect(find.text('Off route. New route?'), findsNothing);
  });

  testWidgets('flight mode: saved trip pack shows the map and every turn', (
    tester,
  ) async {
    final g = Gate();
    await planFixture(tester, g);

    // 1. Save the trip pack while online.
    final dl = find.byKey(const ValueKey('pack-download'));
    if (dl.evaluate().isNotEmpty) {
      await tester.ensureVisible(dl);
      await tester.tap(dl);
    }
    final packs = packsOf(tester);
    final tripId = navOf(tester).trip!.id;
    await waitFor(
      tester,
      () => packs.pack(tripId)?.isDone == true,
      timeout: const Duration(minutes: 5),
      what: 'the trip pack to download',
    );
    final regions = await ml.getListOfRegions();
    expect(regions, isNotEmpty, reason: 'MapLibre has no offline regions');
    debugPrint('Trip pack saved: ${regions.length} offline regions');

    // 2. Flight mode on. The helper script does this; by hand, switch it on
    //    from the emulator's quick settings now.
    gate('flight-mode on');
    var online = true;
    final end = DateTime.now().add(const Duration(minutes: 2));
    while (online && DateTime.now().isBefore(end)) {
      online = await g.net.isOnline();
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(online, isFalse, reason: 'Turn on flight mode within 2 minutes');
    g.proxyOnline = false;
    final routeCalls = g.routing.calls;

    try {
      // 3. Start and ride the whole route with no network.
      await tester.tap(find.byKey(const ValueKey('start-ride')));
      await run(tester, const Duration(seconds: 2));
      expect(find.byType(RidingScreen), findsOneWidget);
      expect(find.text('Map not saved for offline yet'), findsNothing);
      gate('screenshot offline_riding_start');
      final seen = await rideAndReadBanners(tester, g);
      expect(seen, FixtureRoute.expectedBanners);
      expect(g.routing.calls, routeCalls, reason: 'no routing while offline');
      gate('screenshot offline_arrived');
    } finally {
      gate('flight-mode off');
    }
  });

  testWidgets('search with no network says so and keeps saved places', (
    tester,
  ) async {
    final g = Gate();
    g.proxyOnline = false;
    g.fix(FixtureRoute.ride().first);
    await tester.pumpWidget(g.app());
    await run(tester, const Duration(seconds: 2));
    await tester.tap(find.byKey(const ValueKey('where-to')));
    await run(tester, const Duration(seconds: 1));
    await tester.enterText(
      find.byKey(const ValueKey('search-field')),
      'hennur',
    );
    await run(tester, const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('search-error')), findsOneWidget);
    gate('screenshot offline_search');
  });
}

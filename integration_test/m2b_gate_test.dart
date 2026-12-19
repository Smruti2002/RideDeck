// M2b gate tests for the Android Studio emulator (solo safety and range kit).
//
//   tool/emulator_gate.sh m2b
//
// Texts really go through Android's SMS on the emulator (its modem accepts
// any number), and the script saves the "sent" box to build/gate.
//
// 1. Crash, real sensors: GPS fixes say the bike is riding at 50 km/h; the
//    script sets the emulator's accelerometer to a 6 g hit and then to the
//    phone lying on its side, and the bike stops. The countdown must start
//    from the real sensor stream, and with no Cancel, the SOS text must go.
// 2. Home-safe check-in: a route ride whose deadline passes asks "Are you
//    OK?" for 2 minutes, then texts the check-in contact.
// 3. Flight mode: the trip pack's places (pumps, food, hospital) work with
//    no network; an SOS with the radio off waits and is sent by itself once
//    flight mode is off.
//
// Lines starting with "RIDEDECK_GATE:" are instructions for the script.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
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
import 'package:ridedeck/state/ride_state.dart';
import 'package:ridedeck/state/safety_state.dart';
import 'package:ridedeck/ui/map/maplibre_map_view.dart';
import 'package:ridedeck/ui/riding_screen.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// The emulator's modem takes any number; nothing leaves the computer.
const contact = '+15555550100';

class Gate {
  Gate() {
    dash = DashboardState(positionOverride: _gps.stream);
  }

  final _gps = StreamController<Fix>.broadcast();
  late final DashboardState dash;
  final rides = MemoryRideStore();
  final routing = FixtureRoutingService();
  final search = FixtureSearchService();
  final net = ConnectivityNetwork();

  Future<void> seedSafety({int bufferMin = 30}) => rides.putJson('safety', {
    'riderName': 'Gate Rider',
    'contacts': [
      {'name': 'Gate Contact', 'number': contact, 'gets': 'both'},
    ],
    'checkInOn': true,
    'checkInMode': 'always',
    'bufferMin': bufferMin,
    'crashOn': true,
  });

  Widget app() => RideDeckRoot(
    dashboard: dash,
    store: MemoryPlaceStore(),
    rideStore: rides,
    search: search,
    routing: routing,
    engine: MapLibreOfflineEngine(),
    network: net,
    mapBuilder: mapLibreBuilder(MapProviderConfig.defaults),
  );

  void fix(Fix f) => dash.onFix(f);

  set proxyOnline(bool v) {
    routing.online = v;
    search.online = v;
  }
}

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
    await tester.pump(const Duration(milliseconds: 100));
  }
}

T read<T>(WidgetTester tester) =>
    Provider.of<T>(tester.element(find.byType(MaterialApp)), listen: false);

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

/// Waits for the latest texts to reach the network (or not) and logs it.
Future<void> waitForSent(
  WidgetTester tester,
  SafetyController s, {
  Duration timeout = const Duration(minutes: 1),
}) async {
  await waitFor(
    tester,
    () => s.sendStatus?.startsWith('Text sent') ?? false,
    timeout: timeout,
    what: 'Android to report the text sent (status: ${s.sendStatus})',
  );
  debugPrint('M2b gate: ${s.sendStatus}');
  gate('sms-inbox');
  await run(tester, const Duration(seconds: 3));
}

Future<void> holdSos(WidgetTester tester, Finder f) async {
  final g = await tester.startGesture(tester.getCenter(f));
  await run(tester, const Duration(milliseconds: 3400));
  await g.up();
  await run(tester, const Duration(seconds: 1));
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  setUpAll(() async {
    gate('grant-location');
    await Future<void>.delayed(const Duration(seconds: 6));
    await mapEngineSetup();
  });

  testWidgets('crash from the real accelerometer sends SOS by SMS', (
    tester,
  ) async {
    final g = Gate();
    await g.seedSafety();
    g.fix(FixtureRoute.ride().first);
    await tester.pumpWidget(g.app());
    await run(tester, const Duration(seconds: 2));
    final s = read<SafetyController>(tester);
    await waitFor(tester, () => s.smsAllowed, what: 'SMS permission');

    // What the phone's own sensor stream reports, for the log.
    var peakG = 0.0;
    final watch = accelerometerEventStream().listen((e) {
      final g0 = math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z) / 9.81;
      if (g0 > peakG) peakG = g0;
    });
    try {
      await tester.tap(find.byKey(const ValueKey('just-ride')));
      await run(tester, const Duration(seconds: 2));
      expect(read<RideController>(tester).recording, isTrue);

      // 15 s riding at 50 km/h arms the detector.
      final route = FixtureRoute.ride();
      for (var i = 0; i < 15; i++) {
        g.fix(route[i * 2].copyWith(time: DateTime.now(), speedMs: 50 / 3.6));
        await run(tester, const Duration(seconds: 1));
      }
      expect(
        s.crash.armedAt(DateTime.now()),
        isTrue,
        reason: 'detector not armed',
      );

      // The hit, then the bike stops and the phone lies on its side.
      gate('accel 58 0 9.8');
      await run(tester, const Duration(milliseconds: 1500));
      gate('accel 9.8 0 0.3');
      final stopAt = route[30].point;
      for (var i = 0; i < 25 && !s.crashCounting; i++) {
        g.fix(
          Fix(point: stopAt, time: DateTime.now(), speedMs: 0, accuracyM: 5),
        );
        await run(tester, const Duration(seconds: 1));
      }
      debugPrint('M2b gate: sensor peak ${peakG.toStringAsFixed(1)} g');
      expect(
        s.crashCounting,
        isTrue,
        reason:
            'no countdown (sensor peak ${peakG.toStringAsFixed(1)} g; '
            'needs 4 g for 50 ms)',
      );
      gate('screenshot m2b_crash_countdown');

      // Nobody cancels: 30 s, then the SOS goes by SMS.
      await waitFor(
        tester,
        () => s.sosActive,
        timeout: const Duration(seconds: 40),
        what: 'the countdown to send SOS',
      );
      expect(find.byKey(const ValueKey('emergency-screen')), findsOneWidget);
      await waitForSent(tester, s);
      gate('screenshot m2b_sos_sent');
      await tester.tap(find.byKey(const ValueKey('sos-ok')));
      await run(tester, const Duration(seconds: 3));
      expect(s.sosActive, isFalse);
    } finally {
      await watch.cancel();
      gate('accel 0 9.77 0.81');
    }
  });

  testWidgets('home-safe check-in asks, then texts after 2 minutes', (
    tester,
  ) async {
    final g = Gate();
    await g.seedSafety(bufferMin: 15);
    await planFixture(tester, g);
    await tester.tap(find.byKey(const ValueKey('start-ride')));
    await run(tester, const Duration(seconds: 2));
    // The trip pack may still be saving: start anyway.
    final anyway = find.text('Start anyway');
    if (anyway.evaluate().isNotEmpty) {
      await tester.tap(anyway);
      await run(tester, const Duration(seconds: 2));
    }
    expect(find.byType(RidingScreen), findsOneWidget);
    final s = read<SafetyController>(tester);
    expect(s.checkIn?.active, isTrue);
    expect(find.textContaining('Home by'), findsOneWidget);
    gate('screenshot m2b_checkin_chip');

    // The rider stops short of the destination and doesn't arrive.
    s.checkIn!.deadline = DateTime.now().add(const Duration(seconds: 5));
    await waitFor(
      tester,
      () => s.checkInAsking,
      timeout: const Duration(seconds: 20),
      what: '"Are you OK?"',
    );
    expect(find.byKey(const ValueKey('checkin-ask')), findsOneWidget);
    gate('screenshot m2b_checkin_ask');
    final askedAt = DateTime.now();
    await waitFor(
      tester,
      () => s.sendStatus != null,
      timeout: const Duration(minutes: 3),
      what: 'the check-in text',
    );
    final waited = DateTime.now().difference(askedAt);
    debugPrint('M2b gate: check-in text after ${waited.inSeconds} s of asking');
    expect(waited.inSeconds, inInclusiveRange(115, 140));
    await waitForSent(tester, s);
  });

  testWidgets('flight mode: places work offline, SOS waits for signal', (
    tester,
  ) async {
    final g = Gate();
    await g.seedSafety();
    await planFixture(tester, g);
    final packs = read<TripPackManager>(tester);
    final tripId = read<NavigationController>(tester).trip!.id;
    final dl = find.byKey(const ValueKey('pack-download'));
    if (dl.evaluate().isNotEmpty) {
      await tester.ensureVisible(dl);
      await tester.tap(dl);
    }
    await waitFor(
      tester,
      () =>
          packs.pack(tripId)?.isDone == true && packs.pack(tripId)!.placesSaved,
      timeout: const Duration(minutes: 5),
      what: 'the trip pack and its places',
    );
    debugPrint(
      'M2b gate: ${packs.pack(tripId)!.places.length} places saved with the pack',
    );

    gate('flight-mode on');
    var online = true;
    final end = DateTime.now().add(const Duration(minutes: 2));
    while (online && DateTime.now().isBefore(end)) {
      online = await g.net.isOnline();
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(online, isFalse, reason: 'flight mode did not turn on');
    g.proxyOnline = false;
    try {
      await tester.tap(find.byKey(const ValueKey('start-ride')));
      await run(tester, const Duration(seconds: 2));
      final s = read<SafetyController>(tester);
      for (final f in FixtureRoute.ride().take(5)) {
        g.fix(f.copyWith(time: DateTime.now()));
        await run(tester, const Duration(milliseconds: 300));
      }
      expect(s.restStops, isNotEmpty);
      final food = find.byKey(const ValueKey('food-button'));
      expect(
        find.descendant(of: food, matching: find.textContaining('WC ✓')),
        findsOneWidget,
      );
      gate('screenshot m2b_offline_food_wc');

      await holdSos(tester, find.byKey(const ValueKey('riding-sos')));
      expect(find.byKey(const ValueKey('emergency-screen')), findsOneWidget);
      await run(tester, const Duration(seconds: 2));
      expect(find.textContaining('Hennur Hospital'), findsOneWidget);
      await waitFor(
        tester,
        () => s.sendStatus?.startsWith('No signal') ?? false,
        timeout: const Duration(seconds: 45),
        what: 'Android to report no signal (status: ${s.sendStatus})',
      );
      debugPrint('M2b gate: radio off -> ${s.sendStatus}');
      gate('screenshot m2b_sos_no_signal');
    } finally {
      gate('flight-mode off');
    }
    final s = read<SafetyController>(tester);
    // Retried every minute; the radio takes a while to come back.
    await waitForSent(tester, s, timeout: const Duration(minutes: 5));
    gate('screenshot m2b_sos_sent_after_signal');
    await tester.tap(find.byKey(const ValueKey('sos-ok')));
    await run(tester, const Duration(seconds: 3));
  });
}

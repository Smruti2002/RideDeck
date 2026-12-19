import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:provider/provider.dart';

import 'config.dart';
import 'core/nav/route.dart';
import 'dev/fixture_services.dart';
import 'services/map/map_services.dart';
import 'services/map/maplibre_offline.dart';
import 'services/map/network.dart';
import 'services/map/place_store.dart';
import 'services/map/provider_config.dart';
import 'services/map/proxy_client.dart';
import 'services/map/trip_pack.dart';
import 'services/map/trip_pack_manager.dart';
import 'services/navigation_launcher.dart';
import 'services/ride/ride_store.dart';
import 'state/dashboard_state.dart';
import 'state/garage_state.dart';
import 'state/navigation_state.dart';
import 'state/places_state.dart';
import 'state/ride_state.dart';
import 'state/safety_state.dart';
import 'ui/safety_overlay.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'ui/home_screen.dart';
import 'ui/map/map_scene.dart';
import 'ui/map/maplibre_map_view.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations(DeviceOrientation.values);

  final appCheck = await _startAppCheck();
  // Remote config will feed this map later; every URL in it is checked
  // against the allow-list.
  final config = MapProviderConfig.fromMap({
    'proxyUrl': AppConfig.proxyUrl,
  }, allowDebugHosts: !const bool.fromEnvironment('dart.vm.product'));
  unawaited(mapEngineSetup());

  PlaceStore store;
  try {
    store = await SqlitePlaceStore.open();
  } catch (e) {
    debugPrint('database unavailable, using memory: $e');
    store = MemoryPlaceStore();
  }
  RideStore rides;
  try {
    rides = await SqliteRideStore.open();
  } catch (e) {
    debugPrint('ride database unavailable, using memory: $e');
    rides = MemoryRideStore();
  }
  final proxy = ProxyClient(baseUrl: config.proxyUrl, appCheckToken: appCheck);
  // Emulator testing without the proxy: the fixture route and its GPX files.
  const fixtures = bool.fromEnvironment('FIXTURE_ROUTING');

  runApp(
    RideDeckRoot(
      dashboard: DashboardState(),
      store: store,
      rideStore: rides,
      search: fixtures ? FixtureSearchService() : ProxySearchService(proxy),
      routing: fixtures ? FixtureRoutingService() : ProxyRoutingService(proxy),
      engine: MapLibreOfflineEngine(),
      network: ConnectivityNetwork(),
      mapBuilder: mapLibreBuilder(config),
      config: config,
    ),
  );
}

/// App Check proves to the proxy that calls come from this app on a real
/// phone. Without Firebase settings (a plain `flutter run`) there is no
/// token, and only a proxy running locally with checks off will answer.
Future<Future<String?> Function()> _startAppCheck() async {
  if (!AppConfig.hasFirebase) return () async => null;
  try {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: AppConfig.firebaseApiKey,
        appId: AppConfig.firebaseAppId,
        messagingSenderId: AppConfig.firebaseSenderId,
        projectId: AppConfig.firebaseProjectId,
      ),
    );
    await FirebaseAppCheck.instance.activate(
      providerAndroid: AppConfig.appCheckDebug
          ? const AndroidDebugProvider()
          : const AndroidPlayIntegrityProvider(),
    );
    return () async {
      try {
        return await FirebaseAppCheck.instance.getToken();
      } catch (e) {
        debugPrint('App Check token failed: $e');
        return null;
      }
    };
  } catch (e) {
    debugPrint('Firebase setup failed: $e');
    return () async => null;
  }
}

/// Map engine settings OpenFreeMap asks for. Also used by the emulator gate.
Future<void> mapEngineSetup() async {
  try {
    // OpenFreeMap asks for a unique User-Agent and at most 4 parallel
    // requests for offline downloads.
    await ml.setHttpHeaders({
      'User-Agent': 'RideDeck/1.0 (+https://github.com/Smruti2002/RideDeck)',
    });
    await ml.setOfflineMaxConcurrentRequests(maxRequestsPerHost: 4);
  } catch (e) {
    debugPrint('map engine setup failed: $e');
  }
}

/// Wires the app's state and services. Tests build it with fakes.
class RideDeckRoot extends StatelessWidget {
  const RideDeckRoot({
    super.key,
    required this.dashboard,
    required this.store,
    required this.rideStore,
    required this.search,
    required this.routing,
    required this.engine,
    required this.network,
    required this.mapBuilder,
    this.config = MapProviderConfig.defaults,
    this.home = const HomeScreen(),
    this.startDashboard = true,
    this.accel,
  });

  /// Accelerometer for crash detection (sensors_plus on the phone; a fake
  /// in tests).
  final Stream<AccelSample> Function()? accel;

  /// Start GPS, battery and sensors (off in widget tests).
  final bool startDashboard;

  final DashboardState dashboard;
  final PlaceStore store;
  final RideStore rideStore;
  final SearchService search;
  final RoutingService routing;
  final OfflineMapEngine engine;
  final NetworkInfo network;
  final MapViewBuilder mapBuilder;
  final MapProviderConfig config;
  final Widget home;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<SearchService>.value(value: search),
        Provider<RoutingService>.value(value: routing),
        Provider<MapViewBuilder>.value(value: mapBuilder),
        ChangeNotifierProvider<DashboardState>(
          create: (_) {
            if (startDashboard) dashboard.start();
            return dashboard;
          },
        ),
        ChangeNotifierProvider<PlacesState>(
          create: (_) => PlacesState(store)..load(),
        ),
        ChangeNotifierProvider<TripPackManager>(
          create: (_) => TripPackManager(
            store: store,
            engine: engine,
            network: network,
            config: config,
            freeBytes: dashboard.bridge.freeBytes,
            corridor: search.corridor,
          )..load(),
        ),
        ChangeNotifierProvider<GarageState>(
          create: (_) => GarageState(rideStore)..load(),
        ),
        ChangeNotifierProvider<RideController>(
          lazy: false,
          create: (ctx) {
            final garage = ctx.read<GarageState>();
            final rides = RideController(
              store: rideStore,
              fixes: dashboard.fixes,
              reverse: (p) async => (await search.reverse(p))?.name,
              freeBytes: dashboard.bridge.freeBytes,
              onRecordingChanged: dashboard.setRecording,
              onRideEnded: (r, last) {
                garage.addRideDistance(r.stats.distanceM / 1000);
                if (last != null) garage.park(last);
              },
            )..load();
            // Battery under 5%: save and end the ride.
            dashboard.addListener(
              () =>
                  rides.onBattery(dashboard.batteryPercent, dashboard.charging),
            );
            return rides;
          },
        ),
        ChangeNotifierProvider<NavigationController>(
          // Created at once so it hears every GPS fix from the start.
          lazy: false,
          create: (ctx) =>
              NavigationController(
                  search: search,
                  routing: routing,
                  store: store,
                  packs: ctx.read<TripPackManager>(),
                  fixes: dashboard.fixes,
                  profile: () => dashboard.travelMode == TravelMode.car
                      ? RouteProfile.auto
                      : RouteProfile.motorcycle,
                  speak: dashboard.bridge.speak,
                )
                ..lastFix = dashboard.lastFix
                ..load(),
        ),
        ChangeNotifierProvider<SafetyController>(
          lazy: false,
          create: (ctx) {
            final rides = ctx.read<RideController>();
            final nav = ctx.read<NavigationController>();
            final packs = ctx.read<TripPackManager>();
            final garage = ctx.read<GarageState>();
            final safety = SafetyController(
              store: rideStore,
              bridge: dashboard.bridge,
              fixes: dashboard.fixes,
              accel: accel ?? (startDashboard ? phoneAccelerometer : null),
              recording: () => rides.recording,
              currentStopStart: () => rides.currentStop?.start,
              ridingSinceStopS: () => rides.analyzer?.ridingSinceStopS ?? 0,
              speak: dashboard.bridge.speak,
              startTicker: startDashboard,
            )..lastFix = dashboard.lastFix;
            safety.load();
            void sync() {
              final trip = nav.trip;
              final pack = trip == null ? null : packs.pack(trip.id);
              final riding = nav.riding;
              safety.updateRoute(
                places: riding && pack != null && pack.placesSaved
                    ? pack.places
                    : null,
                riderAlongM: riding ? nav.snapshot?.fix.alongM : null,
                routeLengthM: riding ? nav.follower?.geometry.lengthM : null,
                rangeKm: garage.rangeKm(
                  rideKm: rides.active ? rides.stats!.distanceM / 1000 : 0,
                ),
              );
            }

            nav.addListener(sync);
            packs.addListener(sync);
            garage.addListener(sync);
            rides.addListener(() {
              safety.onRecordingChanged();
              sync();
            });
            return safety;
          },
        ),
      ],
      child: RideDeckApp(home: home),
    );
  }
}

class RideDeckApp extends StatelessWidget {
  const RideDeckApp({super.key, this.home = const HomeScreen()});
  final Widget home;

  @override
  Widget build(BuildContext context) {
    final night = context.select<DashboardState, bool>((s) => s.nightMode);
    return MaterialApp(
      title: 'RideDeck',
      debugShowCheckedModeBanner: false,
      themeMode: night ? ThemeMode.dark : ThemeMode.light,
      theme: rideTheme(false),
      darkTheme: rideTheme(true),
      home: home,
      // Crash countdown, "Are you OK?" and the emergency screen show over
      // whatever screen is open.
      builder: (context, child) => SafetyOverlay(child: child!),
    );
  }
}

/// 100 samples a second while crash detection is armed. Stamped with the
/// wall clock, like the GPS speeds the detector compares them with.
Stream<AccelSample> phoneAccelerometer() => accelerometerEventStream(
  samplingPeriod: const Duration(milliseconds: 10),
).map((e) => (t: DateTime.now(), x: e.x, y: e.y, z: e.z));

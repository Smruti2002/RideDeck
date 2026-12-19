import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/fix.dart';
import 'package:ridedeck/dev/fixture_services.dart';
import 'package:ridedeck/main.dart';
import 'package:ridedeck/services/map/place_store.dart';
import 'package:ridedeck/services/map/trip_pack.dart';
import 'package:ridedeck/services/ride/ride_store.dart';
import 'package:ridedeck/state/dashboard_state.dart';
import 'package:ridedeck/ui/home_screen.dart';
import 'package:ridedeck/ui/map/schematic_map_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

/// The whole app with fake services and the schematic map.
class Harness {
  Harness() {
    SharedPreferences.setMockInitialValues({});
  }

  final store = MemoryPlaceStore();
  final rideStore = MemoryRideStore();
  final routing = FixtureRoutingService();
  final search = FixtureSearchService();
  final engine = FakeOfflineEngine();
  final net = FixedNetwork();
  final dash = DashboardState();

  /// Free space the phone reports (the Kotlin side isn't there in tests).
  int freeBytes = 8 * 1024 * 1024 * 1024;

  Widget app({Widget home = const HomeScreen()}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('ridedeck/platform'), (
          call,
        ) async {
          if (call.method == 'getFreeBytes') return freeBytes;
          return null;
        });
    return RideDeckRoot(
      dashboard: dash,
      store: store,
      rideStore: rideStore,
      search: search,
      routing: routing,
      engine: engine,
      network: net,
      mapBuilder: schematicMapBuilder,
      startDashboard: false,
      home: home,
    );
  }

  void fix(Fix f) => dash.onFix(f);

  set offline(bool v) {
    routing.online = !v;
    search.online = !v;
    net.set(!v);
  }
}

Future<void> setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Pumps a few frames without waiting for endless animations to settle.
Future<void> settle(WidgetTester tester, [int frames = 10]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const phoneSizes = [
  Size(411, 891),
  Size(891, 411),
  Size(360, 640),
  Size(640, 360),
];

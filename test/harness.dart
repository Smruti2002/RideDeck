import 'dart:async';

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
import 'package:ridedeck/state/safety_state.dart';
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

  /// Platform calls the app made (SMS, alarm, …), and the SMS grant.
  final calls = <MethodCall>[];
  bool smsGranted = true;

  /// Whether the phone has signal: texts fail with none.
  bool signal = true;

  /// Delivers the Kotlin side's SMS sent-result to the app.
  Future<void> smsResult(String id, String to, bool ok) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            'ridedeck/platform',
            const StandardMethodCodec().encodeMethodCall(
              MethodCall('smsResult', {
                'id': id,
                'to': to,
                'part': 0,
                'parts': 1,
                'ok': ok,
              }),
            ),
            (_) {},
          );
  List<MethodCall> sms() => [
    for (final c in calls)
      if (c.method == 'sendSms') c,
  ];

  /// Fake accelerometer for crash detection.
  final accel = StreamController<AccelSample>.broadcast();

  Widget app({Widget home = const HomeScreen()}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('ridedeck/platform'), (
          call,
        ) async {
          calls.add(call);
          switch (call.method) {
            case 'getFreeBytes':
              return freeBytes;
            case 'hasSmsPermission' || 'askSmsPermission':
              return smsGranted;
            case 'sendSms':
              final to = (call.arguments['to'] as List).cast<String>();
              // Android's sent-result broadcast, a moment later.
              for (final n in to) {
                Future.microtask(
                  () => smsResult(call.arguments['id'] as String, n, signal),
                );
              }
              return {'sent': to.length};
            case 'openSmsComposer':
              return true;
            case 'pickContact':
              return {'name': 'Asha', 'number': '+91 98450 00000'};
          }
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
      accel: () => accel.stream,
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

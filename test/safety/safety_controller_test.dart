import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/fix.dart';
import 'package:ridedeck/core/fuel/fuel_range.dart';
import 'package:ridedeck/core/geo.dart';
import 'package:ridedeck/core/safety/places.dart';
import 'package:ridedeck/services/platform_bridge.dart';
import 'package:ridedeck/services/ride/ride_store.dart';
import 'package:ridedeck/state/safety_state.dart';

/// The safety controller against a fake clock and a fake Kotlin side.
class Rig {
  Rig({this.smsGranted = true}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('ridedeck/platform'), (
          call,
        ) async {
          calls.add(call);
          switch (call.method) {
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
          }
          return null;
        });
    c = SafetyController(
      store: store,
      bridge: PlatformBridge(),
      fixes: fixes.stream,
      accel: () => accel.stream,
      recording: () => recording,
      currentStopStart: () => stopStart,
      ridingSinceStopS: () => ridden,
      speak: (t) async => spoken.add(t),
      clock: () => now,
      startTicker: false,
    );
  }

  bool smsGranted;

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
  final store = MemoryRideStore();
  final fixes = StreamController<Fix>.broadcast();
  final accel = StreamController<AccelSample>.broadcast();
  final calls = <MethodCall>[];
  final spoken = <String>[];
  DateTime now = DateTime(2026, 12, 19, 18);
  bool recording = false;
  DateTime? stopStart;
  double ridden = 0;
  late final SafetyController c;

  List<String> texts() => [
    for (final m in calls)
      if (m.method == 'sendSms' || m.method == 'openSmsComposer')
        m.arguments['text'] as String,
  ];
  bool called(String m) => calls.any((c) => c.method == m);

  /// Every number texted, in order.
  List<String> recipients() => [
    for (final m in calls)
      if (m.method == 'sendSms') ...(m.arguments['to'] as List).cast<String>(),
  ];

  Future<void> setUp() async {
    await c.load();
    c.riderName = 'Smruti';
    c.contacts = [
      EmergencyContact(name: 'Mum', number: '+911111'),
      EmergencyContact(name: 'Ravi', number: '+912222', gets: ContactGets.sos),
    ];
    await c.setCheckInOn(true);
    await c.setCrashOn(true);
  }

  /// Advance the clock one second at a time, ticking like the app does.
  Future<void> advance(Duration d) async {
    for (var i = 0; i < d.inSeconds; i++) {
      now = now.add(const Duration(seconds: 1));
      c.tick();
      await pumpEventQueue(times: 5);
    }
  }

  Future<void> fix(double lat, double lng, double kmh) async {
    fixes.add(Fix(point: GeoPoint(lat, lng), time: now, speedMs: kmh / 3.6));
    await pumpEventQueue();
  }

  /// Gravity on z, and a hit of [g] g for 100 ms.
  Future<void> hit(double g) async {
    for (var i = 0; i < 10; i++) {
      accel.add((
        t: now.add(Duration(milliseconds: i * 10)),
        x: g * 9.81,
        y: 0,
        z: 9.81,
      ));
    }
    await pumpEventQueue();
  }

  /// [s] seconds lying still on its side (tilted 90°).
  Future<void> lieStill(int s) async {
    for (var i = 0; i < s * 20; i++) {
      final t = now.add(Duration(milliseconds: i * 50));
      accel.add((t: t, x: 9.81, y: 0, z: 0));
    }
    now = now.add(Duration(seconds: s));
    await pumpEventQueue();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const dest = GeoPoint(12.97, 77.59);

  group('home-safe check-in', () {
    test('nothing texts until contacts are added and it is on', () async {
      final r = Rig();
      await r.c.load();
      r.c.startCheckIn(destinationName: 'Home', destination: dest, etaS: 600);
      expect(r.c.checkIn, isNull);
      await r.advance(const Duration(hours: 1));
      expect(r.texts(), isEmpty);
    });

    test('asks at the deadline, texts check-in contacts 2 min later', () async {
      final r = Rig();
      await r.setUp();
      r.c.startCheckIn(destinationName: 'Home', destination: dest, etaS: 600);
      // 10 min ETA + 30 min buffer.
      expect(r.c.checkIn!.deadline, r.now.add(const Duration(minutes: 40)));
      await r.fix(12.9, 77.5, 40);
      await r.advance(const Duration(minutes: 39, seconds: 59));
      expect(r.c.checkInAsking, isFalse);
      await r.advance(const Duration(seconds: 1));
      expect(r.c.checkInAsking, isTrue);
      expect(r.called('startAlarm'), isTrue);
      expect(r.spoken.last, contains('Are you OK'));
      expect(r.texts(), isEmpty, reason: 'no text while asking');
      await r.advance(const Duration(minutes: 2));
      expect(r.texts(), hasLength(1));
      final sms = r.calls.lastWhere((c) => c.method == 'sendSms');
      expect(sms.arguments['to'], ['+911111'], reason: 'Ravi gets SOS only');
      expect(r.texts().single, contains("Smruti hasn't checked in"));
      expect(
        r.texts().single,
        contains('maps.google.com/?q=12.90000,77.50000'),
      );
      // Never twice.
      await r.advance(const Duration(minutes: 30));
      expect(r.texts(), hasLength(1));
    });

    test('a stop pushes the deadline back by its length', () async {
      final r = Rig();
      await r.setUp();
      r.c.startCheckIn(destinationName: 'Home', destination: dest, etaS: 600);
      final before = r.c.checkIn!.deadline;
      await r.advance(const Duration(minutes: 5));
      r.stopStart = r.now;
      await r.advance(const Duration(minutes: 20));
      r.stopStart = null;
      await r.advance(const Duration(seconds: 1));
      expect(
        r.c.checkIn!.deadline.difference(before).inMinutes,
        inInclusiveRange(20, 21),
      );
    });

    test("I'm safe and extend stop or move the text", () async {
      final r = Rig();
      await r.setUp();
      r.c.startCheckIn(destinationName: 'Home', destination: dest, etaS: 60);
      await r.advance(const Duration(minutes: 31));
      expect(r.c.checkInAsking, isTrue);
      r.c.extendCheckIn(const Duration(minutes: 15));
      expect(r.c.checkInAsking, isFalse);
      expect(r.called('stopAlarm'), isTrue);
      await r.advance(const Duration(minutes: 14));
      expect(r.c.checkInAsking, isFalse);
      await r.advance(const Duration(minutes: 1));
      expect(r.c.checkInAsking, isTrue);
      await r.c.imSafe();
      expect(r.c.checkIn, isNull);
      await r.advance(const Duration(minutes: 10));
      expect(r.texts(), isEmpty);
    });

    test('ending at the destination stops it, with an optional text', () async {
      final r = Rig();
      await r.setUp();
      r.c.reachedText = true;
      r.c.startCheckIn(destinationName: 'Home', destination: dest, etaS: 600);
      final still = await r.c.onRideEnded(const GeoPoint(12.9705, 77.5905));
      expect(still, isFalse);
      expect(r.c.checkIn, isNull);
      expect(r.texts().single, contains('reached Home safely'));
    });

    test('ending away from it keeps it running', () async {
      final r = Rig();
      await r.setUp();
      r.c.startCheckIn(destinationName: 'Home', destination: dest, etaS: 600);
      expect(await r.c.onRideEnded(const GeoPoint(12.8, 77.4)), isTrue);
      expect(r.c.checkIn?.active, isTrue);
    });

    test('survives an app restart', () async {
      final r = Rig();
      await r.setUp();
      r.c.startCheckIn(destinationName: 'Home', destination: dest, etaS: 600);
      await pumpEventQueue();
      final again = SafetyController(
        store: r.store,
        bridge: PlatformBridge(),
        fixes: const Stream.empty(),
        clock: () => r.now,
        startTicker: false,
      );
      await again.load();
      expect(again.checkIn?.destinationName, 'Home');
      expect(again.contacts, hasLength(2));
      expect(again.riderName, 'Smruti');
    });

    test('without SMS permission it opens a ready text instead', () async {
      final r = Rig(smsGranted: false);
      await r.setUp();
      await r.c.sendTest();
      expect(r.called('sendSms'), isFalse);
      expect(r.called('openSmsComposer'), isTrue);
      expect(r.c.sendStatus, contains('Tap Send'));
    });
  });

  group('texts with no signal', () {
    test('failed texts go again every minute until sent', () async {
      final r = Rig();
      await r.setUp();
      r.signal = false;
      await r.c.triggerSos();
      await pumpEventQueue();
      expect(r.c.sendStatus, startsWith('No signal: 2 texts waiting'));
      expect(r.texts(), hasLength(2));
      await r.advance(const Duration(seconds: 59));
      expect(r.texts(), hasLength(2), reason: 'not before a minute');
      await r.advance(const Duration(seconds: 1));
      expect(r.texts(), hasLength(4), reason: 'both tried again');
      r.signal = true;
      await r.advance(const Duration(minutes: 1));
      expect(r.texts(), hasLength(6));
      expect(r.c.sendStatus, startsWith('Text sent to 2 contacts'));
      // Sent texts are not sent again.
      final before = r.texts().length;
      await r.advance(const Duration(minutes: 3));
      expect(
        r.texts().where((t) => t.startsWith('RideDeck SOS')).length,
        before,
      );
    });

    test('gives up after 2 hours and says to call 112', () async {
      final r = Rig();
      await r.setUp();
      r.signal = false;
      await r.c.sendTest();
      await r.advance(const Duration(hours: 2, seconds: 1));
      expect(r.c.sendStatus, contains('Could not send'));
      expect(r.c.sendStatus, contains('112'));
      final n = r.texts().length;
      await r.advance(const Duration(minutes: 5));
      expect(r.texts(), hasLength(n));
    });
  });

  group('crash and SOS', () {
    Future<Rig> riding() async {
      final r = Rig();
      await r.setUp();
      r.recording = true;
      r.c.onRecordingChanged();
      for (var i = 0; i < 12; i++) {
        await r.fix(12.9, 77.5, 50);
        r.now = r.now.add(const Duration(seconds: 1));
      }
      return r;
    }

    test('hit, stop and lying still start the countdown, then SOS', () async {
      final r = await riding();
      await r.hit(6);
      await r.fix(12.9, 77.5, 2);
      await r.lieStill(11);
      expect(r.c.crashCounting, isTrue);
      expect(r.called('startAlarm'), isTrue);
      expect(r.called('setShowWhenLocked'), isTrue);
      expect(r.texts(), isEmpty);
      await r.advance(const Duration(seconds: 30));
      expect(r.c.sosActive, isTrue);
      expect(r.texts().toSet().single, contains('may have crashed'));
      expect(r.recipients(), ['+911111', '+912222']);
      expect(r.c.sendStatus, startsWith('Text sent to 2 contacts'));
      // Updates every 5 minutes for 30 minutes, then stop (6 × 2 contacts).
      await r.advance(const Duration(minutes: 31));
      expect(r.texts().where((t) => t.contains('location at')), hasLength(12));
      await r.advance(const Duration(minutes: 10));
      expect(r.texts().where((t) => t.contains('location at')), hasLength(12));
    });

    test('cancel within 30 s sends nothing', () async {
      final r = await riding();
      await r.hit(6);
      await r.fix(12.9, 77.5, 2);
      await r.lieStill(11);
      expect(r.c.crashCounting, isTrue);
      await r.advance(const Duration(seconds: 20));
      await r.c.cancelCrash();
      await r.advance(const Duration(minutes: 2));
      expect(r.texts(), isEmpty);
      expect(r.c.sosActive, isFalse);
    });

    test('a hard bump while riding on does nothing', () async {
      final r = await riding();
      await r.hit(6);
      for (var i = 0; i < 15; i++) {
        await r.fix(12.9, 77.5, 45);
        r.now = r.now.add(const Duration(seconds: 1));
      }
      await r.advance(const Duration(minutes: 1));
      expect(r.c.crashCounting, isFalse);
      expect(r.texts(), isEmpty);
    });

    test('sensors stay off when not recording or crash is off', () async {
      final r = Rig();
      await r.setUp();
      expect(r.accel.hasListener, isFalse, reason: 'not recording');
      r.recording = true;
      r.c.onRecordingChanged();
      expect(r.accel.hasListener, isTrue);
      await r.c.setCrashOn(false);
      expect(r.accel.hasListener, isFalse);
    });

    test("manual SOS, rate limit, and I'm OK", () async {
      final r = Rig();
      await r.setUp();
      await r.fix(12.9, 77.5, 0);
      await r.c.triggerSos();
      expect(r.texts(), hasLength(2));
      expect(r.texts().first, startsWith('RideDeck SOS from Smruti'));
      await r.c.triggerSos();
      expect(r.texts(), hasLength(2), reason: 'one burst per 10 min');
      expect(r.c.sendStatus, contains('SOS was sent'));
      await r.c.imOk();
      expect(r.texts().last, contains('says they are OK'));
      await r.advance(const Duration(minutes: 20));
      expect(r.texts(), hasLength(4), reason: 'no updates after OK');
    });
  });

  group('fuel range and breaks', () {
    CorridorPlace pump(String name, double km) => CorridorPlace(
      id: name,
      kind: CorridorKind.fuel,
      name: name,
      point: const GeoPoint(0, 0),
      alongM: km * 1000,
      tags: const {'toilets': 'yes'},
    );

    test('warns once that the next gap is out of range, speaks it', () async {
      final r = Rig();
      await r.c.load();
      final places = [pump('Tandi', 12), pump('Sarchu', 352)];
      r.c.updateRoute(
        places: places,
        riderAlongM: 0,
        routeLengthM: 400000,
        rangeKm: 210,
      );
      expect(r.c.alert, SafetyAlert.range);
      expect(
        r.c.range!.warning,
        'Next pump after Tandi is 340 km away; range about 210 km. '
        'Fill up at Tandi (12 km).',
      );
      expect(r.spoken, hasLength(1));
      r.c.updateRoute(
        places: places,
        riderAlongM: 1000,
        routeLengthM: 400000,
        rangeKm: 209,
      );
      expect(r.spoken, hasLength(1), reason: 'not every fix');
      r.c.dismissRange();
      expect(r.c.alert, isNull);
    });

    test('under 50 km with no route: amber and spoken', () async {
      final r = Rig();
      await r.c.load();
      r.c.updateRoute(rangeKm: 40);
      expect(r.c.range!.level, RangeLevel.low);
      expect(r.spoken.single, contains('range about 40 km'));
    });

    test('2 hours without a stop suggests a break, snooze 30 min', () async {
      final r = Rig();
      await r.c.load();
      r.ridden = 7100;
      await r.advance(const Duration(seconds: 1));
      expect(r.c.breakDue, isFalse);
      r.ridden = 7200;
      await r.advance(const Duration(seconds: 1));
      expect(r.c.alert, SafetyAlert.rest);
      expect(r.spoken.last, contains('Two hours'));
      r.c.snoozeBreak();
      await r.advance(const Duration(minutes: 29));
      expect(r.c.breakDue, isFalse);
      await r.advance(const Duration(minutes: 1, seconds: 1));
      expect(r.c.breakDue, isTrue);
    });
  });
}

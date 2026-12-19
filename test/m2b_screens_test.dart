import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ridedeck/core/fuel/fuel_range.dart';
import 'package:ridedeck/dev/fixture_route.dart';
import 'package:ridedeck/state/navigation_state.dart';
import 'package:ridedeck/state/safety_state.dart';
import 'package:ridedeck/ui/dashboard_screen.dart';
import 'package:ridedeck/ui/safety_settings_screen.dart';

import 'harness.dart';
import 'm1b_screens_test.dart' show planAndStart;
import 'm2_screens_test.dart' show garageOf, ridesOf, holdToEnd;

SafetyController safetyOf(WidgetTester tester) =>
    tester.element(find.byType(MaterialApp)).read<SafetyController>();

NavigationController navOf(WidgetTester tester) =>
    tester.element(find.byType(MaterialApp)).read<NavigationController>();

/// Contacts and both features on, as a rider would set them up.
Future<void> setUpSafety(WidgetTester tester) async {
  final s = safetyOf(tester);
  s.riderName = 'Smruti';
  s.contacts = [EmergencyContact(name: 'Mum', number: '+911111')];
  await s.setCheckInOn(true);
  await s.setCrashOn(true);
  await tester.pump();
}

/// The same settings, saved before the app starts.
Future<void> seedSafety(Harness h, {CheckInMode mode = CheckInMode.always}) =>
    h.rideStore.putJson('safety', {
      'riderName': 'Smruti',
      'contacts': [
        {'name': 'Mum', 'number': '+911111', 'gets': 'both'},
      ],
      'checkInOn': true,
      'checkInMode': mode.name,
      'crashOn': true,
    });

/// Holds a widget for [ms] milliseconds.
Future<void> hold(WidgetTester tester, Finder f, int ms) async {
  final g = await tester.startGesture(tester.getCenter(f));
  for (var i = 0; i < ms ~/ 50; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  await g.up();
  await tester.pump();
}

void main() {
  testWidgets('safety settings: add a contact, turn on, send a test', (
    tester,
  ) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    await tester.pumpWidget(h.app(home: const SafetySettingsScreen()));
    await settle(tester, 3);
    // Nothing can be turned on without a contact.
    final sw = tester.widget<SwitchListTile>(
      find.byKey(const ValueKey('checkin-switch')),
    );
    expect(sw.onChanged, isNull);

    await tester.tap(find.byKey(const ValueKey('pick-contact')));
    await settle(tester, 5);
    expect(find.text('Asha'), findsOneWidget, reason: 'picked contact');
    await tester.tap(find.byKey(const ValueKey('form-save')));
    await settle(tester, 5);
    expect(find.byKey(const ValueKey('contact-0')), findsOneWidget);
    expect(find.textContaining('+91 98450 00000'), findsWidgets);

    await tester.ensureVisible(find.byKey(const ValueKey('checkin-switch')));
    await settle(tester, 2);
    await tester.tap(find.byKey(const ValueKey('checkin-switch')));
    await settle(tester, 3);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('crash-switch')),
      200,
    );
    await tester.tap(find.byKey(const ValueKey('crash-switch')));
    await settle(tester, 3);
    final s = safetyOf(tester);
    expect(s.checkInOn, isTrue);
    expect(s.crashOn, isTrue);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('send-test')),
      200,
    );
    await tester.tap(find.byKey(const ValueKey('send-test')));
    await settle(tester, 3);
    final sms = h.sms().single;
    expect(sms.arguments['to'], ['+91 98450 00000']);
    expect(sms.arguments['text'], contains('test'));
    expect(find.textContaining('Text sent to 1 contact'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Saved for the next launch.
    final saved = await h.rideStore.getJson('safety') as Map;
    expect((saved['contacts'] as List).single['name'], 'Asha');
  });

  testWidgets('crash countdown: cancel sends nothing', (tester) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    h.fix(FixtureRoute.ride().first);
    await tester.pumpWidget(h.app());
    await settle(tester, 3);
    await setUpSafety(tester);
    safetyOf(tester).simulateCrash();
    await tester.pump();
    expect(find.byKey(const ValueKey('crash-countdown')), findsOneWidget);
    expect(find.text('Crash detected'), findsOneWidget);
    expect(h.calls.any((c) => c.method == 'startAlarm'), isTrue);
    await tester.tap(find.byKey(const ValueKey('crash-cancel')));
    await settle(tester, 3);
    expect(find.byKey(const ValueKey('crash-countdown')), findsNothing);
    expect(h.calls.any((c) => c.method == 'stopAlarm'), isTrue);
    expect(h.sms(), isEmpty);
  });

  testWidgets('crash countdown runs out: SOS text and emergency screen', (
    tester,
  ) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    h.fix(FixtureRoute.ride().first);
    await tester.pumpWidget(h.app());
    await settle(tester, 3);
    await setUpSafety(tester);
    h.fix(FixtureRoute.ride()[3]);
    final s = safetyOf(tester)..simulateCrash();
    await tester.pump();
    s.crashCountdownUntil = DateTime.now().subtract(const Duration(seconds: 1));
    s.tick();
    await settle(tester, 3);
    expect(find.byKey(const ValueKey('emergency-screen')), findsOneWidget);
    expect(h.sms().single.arguments['text'], contains('may have crashed'));
    expect(h.sms().single.arguments['text'], contains('maps.google.com'));
    expect(find.byKey(const ValueKey('sos-status')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('sos-ok')));
    await settle(tester, 3);
    expect(h.sms().last.arguments['text'], contains('says they are OK'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('just ride: tap SOS opens the emergency screen, hold sends', (
    tester,
  ) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    h.fix(FixtureRoute.ride().first);
    await tester.pumpWidget(h.app());
    await settle(tester, 3);
    await setUpSafety(tester);
    final s = safetyOf(tester);
    s.medical = MedicalId(bloodGroup: 'B+', allergies: 'Penicillin');
    await tester.tap(find.byKey(const ValueKey('just-ride')));
    await settle(tester, 5);
    final sos = find.byKey(const ValueKey('just-ride-sos'));
    expect(sos, findsOneWidget);

    await hold(tester, sos, 200);
    await settle(tester, 3);
    expect(find.byKey(const ValueKey('emergency-screen')), findsOneWidget);
    expect(h.sms(), isEmpty, reason: 'a tap never texts');
    expect(find.textContaining('B+', findRichText: true), findsOneWidget);
    expect(
      find.textContaining('Penicillin', findRichText: true),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('call-112')), findsOneWidget);
    // Nearest hospital from search when there's no route pack.
    expect(find.textContaining('Hospital'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('emergency-close')));
    await settle(tester, 3);
    expect(find.byKey(const ValueKey('emergency-screen')), findsNothing);

    // Letting go before 3 s does nothing; 3 s sends.
    await hold(tester, sos, 2000);
    await settle(tester, 2);
    if (find.byKey(const ValueKey('emergency-close')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const ValueKey('emergency-close')));
      await settle(tester, 2);
    }
    expect(h.sms(), isEmpty);
    await hold(tester, sos, 3200);
    await settle(tester, 3);
    expect(find.byKey(const ValueKey('emergency-screen')), findsOneWidget);
    expect(h.sms().single.arguments['text'], startsWith('RideDeck SOS from'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('check-in: chip, ask at the deadline, I am safe', (tester) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    await seedSafety(h);
    await planAndStart(tester, h);
    final s = safetyOf(tester);
    expect(s.checkIn?.active, isTrue);
    expect(find.textContaining('Home by'), findsOneWidget);

    s.checkIn!.deadline = DateTime.now().subtract(const Duration(seconds: 1));
    s.tick();
    await settle(tester, 3);
    expect(find.byKey(const ValueKey('checkin-ask')), findsOneWidget);
    expect(h.sms(), isEmpty);
    await tester.tap(find.byKey(const ValueKey('checkin-safe')));
    await settle(tester, 3);
    expect(find.byKey(const ValueKey('checkin-ask')), findsNothing);
    expect(s.checkIn, isNull);
    expect(h.sms(), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('check-in "ask me": not this ride starts nothing', (
    tester,
  ) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    await seedSafety(h, mode: CheckInMode.ask);
    h.fix(FixtureRoute.ride().first);
    await tester.pumpWidget(h.app());
    await settle(tester, 3);
    await tester.tap(find.byKey(const ValueKey('where-to')));
    await settle(tester, 5);
    await tester.enterText(
      find.byKey(const ValueKey('search-field')),
      'hennur',
    );
    await settle(tester, 5);
    await tester.tap(find.text(FixtureRoute.destinationName).first);
    await settle(tester, 5);
    await tester.tap(find.byKey(const ValueKey('start-ride')));
    await settle(tester, 5);
    expect(find.byKey(const ValueKey('checkin-start-ask')), findsOneWidget);
    await tester.tap(find.text('Not this ride'));
    await settle(tester, 5);
    expect(safetyOf(tester).checkIn, isNull);
  });

  testWidgets('ending a ride short of the destination asks about the timer', (
    tester,
  ) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    await seedSafety(h);
    await planAndStart(tester, h);
    expect(safetyOf(tester).checkIn?.active, isTrue);
    await tester.tap(find.text('More'));
    await settle(tester, 5);
    await tester.tap(find.text('End ride'));
    await settle(tester, 8);
    expect(find.byKey(const ValueKey('checkin-stop-ask')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('checkin-stop-yes')));
    await settle(tester, 5);
    expect(safetyOf(tester).checkIn, isNull);
    expect(h.sms(), isEmpty);
  });

  testWidgets('Food + WC offers the plaza and adds it as a stop', (
    tester,
  ) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    await planAndStart(tester, h);
    // The trip pack saved the places along the route.
    final s = safetyOf(tester);
    expect(s.places, isNotEmpty);
    expect(s.restStops, isNotEmpty);
    final food = find.byKey(const ValueKey('food-button'));
    expect(food, findsOneWidget);
    expect(
      find.descendant(of: food, matching: find.textContaining('WC ✓')),
      findsOneWidget,
    );
    await tester.tap(food);
    await settle(tester, 5);
    expect(navOf(tester).foodStopSet, isTrue);
    expect(find.textContaining('Tap to undo'), findsOneWidget);
    await tester.tap(food);
    await settle(tester, 5);
    expect(navOf(tester).foodStopSet, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('low fuel range: amber tile and an alert with two buttons', (
    tester,
  ) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    // 1.2 l × 35 km/l × 0.9 ≈ 38 km
    await h.rideStore.putJson('tank', {'tankL': 12, 'leftL': 1.2});
    await planAndStart(tester, h);
    expect(safetyOf(tester).range?.level, RangeLevel.low);
    expect(garageOf(tester).rangeKm(), closeTo(37.8, 0.1));
    expect(find.byKey(const ValueKey('alert-slot')), findsOneWidget);
    expect(find.textContaining('Fuel low: range about'), findsOneWidget);
    expect(find.text('OK'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await settle(tester, 3);
    expect(find.byKey(const ValueKey('alert-slot')), findsNothing);
    expect(find.textContaining('km'), findsWidgets);
  });

  testWidgets('dashboard fuel tile shows range; long-press sets the tank', (
    tester,
  ) async {
    await setSize(tester, const Size(891, 411));
    final h = Harness();
    await tester.pumpWidget(h.app(home: const DashboardScreen()));
    await settle(tester, 3);
    expect(find.byKey(const ValueKey('fuel-range')), findsNothing);
    await tester.longPress(find.byKey(const ValueKey('fuel-tile')));
    await settle(tester, 5);
    await tester.tap(find.byKey(const ValueKey('tank-½')));
    await settle(tester, 5);
    // 6 l × 35 km/l × 0.9 = 189 km
    expect(find.text('189 km range'), findsOneWidget);
    expect(find.byKey(const ValueKey('dash-sos')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('break reminder after 2 hours points to the next stop', (
    tester,
  ) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    await planAndStart(tester, h);
    final s = safetyOf(tester);
    s.breakDue = true;
    s.notifyListeners();
    await settle(tester, 2);
    expect(find.text('Time for a break'), findsOneWidget);
    expect(find.textContaining('Hennur Food Plaza'), findsWidgets);
    await tester.tap(find.text('Later'));
    await settle(tester, 2);
    expect(find.text('Time for a break'), findsNothing);
  });

  for (final size in phoneSizes) {
    testWidgets('safety views fit $size', (tester) async {
      await setSize(tester, size);
      final h = Harness();
      await seedSafety(h);
      await planAndStart(tester, h);
      expect(find.byKey(const ValueKey('riding-sos')), findsOneWidget);
      expect(find.byKey(const ValueKey('food-button')), findsOneWidget);
      for (final t in ['More', 'Rain lock']) {
        expect(find.text(t), findsOneWidget);
      }
      final s = safetyOf(tester)
        ..medical = MedicalId(
          bloodGroup: 'O+',
          allergies: 'None',
          conditions: 'Asthma, carries an inhaler',
          emergencyContact: 'Mum +911111',
        );
      s.simulateCrash();
      await settle(tester, 2);
      expect(tester.takeException(), isNull, reason: 'crash countdown');
      await s.cancelCrash();
      s.openEmergency();
      await settle(tester, 3);
      expect(tester.takeException(), isNull, reason: 'emergency screen');
      s.closeEmergency();
      s.checkIn!.deadline = DateTime.now().subtract(const Duration(seconds: 1));
      s.tick();
      await settle(tester, 2);
      expect(find.byKey(const ValueKey('checkin-ask')), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'check-in ask');
    });

    testWidgets('dashboard and safety settings fit $size', (tester) async {
      await setSize(tester, size);
      final h = Harness();
      await tester.pumpWidget(h.app(home: const DashboardScreen()));
      await settle(tester, 3);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('dash-sos')), findsOneWidget);
      await tester.pumpWidget(h.app(home: const SafetySettingsScreen()));
      await settle(tester, 3);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('hold-to-end in just ride still ends with crash on', (
    tester,
  ) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    h.fix(FixtureRoute.ride().first);
    await tester.pumpWidget(h.app());
    await settle(tester, 3);
    await setUpSafety(tester);
    await tester.tap(find.byKey(const ValueKey('just-ride')));
    await settle(tester, 5);
    expect(h.accel.hasListener, isTrue, reason: 'armed while recording');
    await holdToEnd(tester);
    expect(ridesOf(tester).active, isFalse);
    expect(h.accel.hasListener, isFalse, reason: 'sensors off after ride');
  });
}

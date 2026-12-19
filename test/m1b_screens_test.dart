import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ridedeck/core/nav/banner_text.dart';
import 'package:ridedeck/dev/fixture_route.dart';
import 'package:ridedeck/state/dashboard_state.dart';
import 'package:ridedeck/state/navigation_state.dart';
import 'package:ridedeck/state/places_state.dart';
import 'package:ridedeck/ui/riding_screen.dart';

import 'harness.dart';

/// Search → preview → start, through the real screens.
Future<void> planAndStart(WidgetTester tester, Harness h) async {
  h.fix(FixtureRoute.ride().first);
  await tester.pumpWidget(h.app());
  await settle(tester, 3);
  await tester.tap(find.byKey(const ValueKey('where-to')));
  await settle(tester, 5);
  await tester.enterText(find.byKey(const ValueKey('search-field')), 'hennur');
  await settle(tester, 5);
  await tester.tap(find.text(FixtureRoute.destinationName).first);
  await settle(tester, 5);
  expect(find.text('Fastest'), findsOneWidget);
  expect(find.text('Fun'), findsOneWidget);
  expect(find.text('Simple'), findsOneWidget);
  // On Wi-Fi the trip pack saved itself.
  expect(find.textContaining('map saved ✓'), findsOneWidget);
  await tester.tap(find.byKey(const ValueKey('start-ride')));
  await settle(tester, 5);
  expect(find.byType(RidingScreen), findsOneWidget);
}

void main() {
  for (final size in phoneSizes) {
    testWidgets('home fits $size', (tester) async {
      await setSize(tester, size);
      final h = Harness();
      await tester.pumpWidget(h.app());
      await settle(tester, 3);
      expect(tester.takeException(), isNull);
      expect(find.text('Ready to ride'), findsOneWidget);
      expect(find.text('Just ride'), findsOneWidget);
    });

    testWidgets('riding screen fits $size with every control reachable', (
      tester,
    ) async {
      await setSize(tester, size);
      final h = Harness();
      await planAndStart(tester, h);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('turn-banner')), findsOneWidget);
      for (final t in ['Fuel', 'More', 'Rain lock']) {
        final r = tester.getRect(find.text(t));
        expect(
          r.bottom <= size.height && r.right <= size.width,
          isTrue,
          reason: t,
        );
      }
      // Glove-sized targets: every panel button at least 52 px.
      for (final t in ['Fuel', 'More', 'Rain lock']) {
        final box = tester.getRect(
          find.ancestor(of: find.text(t), matching: find.byType(InkWell)).first,
        );
        expect(box.height, greaterThanOrEqualTo(52), reason: t);
        expect(box.width, greaterThanOrEqualTo(52), reason: t);
      }
    });

    testWidgets('just ride fits $size', (tester) async {
      await setSize(tester, size);
      final h = Harness();
      h.fix(FixtureRoute.ride().first);
      await tester.pumpWidget(h.app());
      await settle(tester, 3);
      await tester.tap(find.byKey(const ValueKey('just-ride')));
      await settle(tester, 5);
      expect(tester.takeException(), isNull);
      for (final t in ['Fuel', 'Tiles', 'Rain lock', 'Hold to end ride']) {
        final r = tester.getRect(find.text(t));
        expect(r.bottom <= size.height, isTrue, reason: t);
      }
    });
  }

  testWidgets('banner follows the ride turn by turn', (tester) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    await planAndStart(tester, h);
    final seen = <String>[];
    for (final f in FixtureRoute.ride()) {
      h.fix(f);
      await tester.pump();
      final t = tester.widget<Text>(find.byKey(const ValueKey('turn-text')));
      if (seen.isEmpty || seen.last != t.data) seen.add(t.data!);
    }
    expect(seen, FixtureRoute.expectedBanners);
    await settle(tester, 2);
    expect(find.text("You've arrived"), findsOneWidget);
  });

  testWidgets('banner distance counts down to the turn', (tester) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    await planAndStart(tester, h);
    final ride = FixtureRoute.ride();
    h.fix(ride[10]);
    await tester.pump();
    final nav = tester
        .element(find.byType(RidingScreen))
        .read<NavigationController>();
    final d = nav.snapshot!.distanceToNextM;
    expect(find.text(formatDistance(d)), findsWidgets);
  });

  testWidgets('off route: big "New route?" with 60 px buttons', (tester) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    await planAndStart(tester, h);
    for (final f in FixtureRoute.ride(leaveAtCorner: 2)) {
      h.fix(f);
      if (tester
          .element(find.byType(RidingScreen))
          .read<NavigationController>()
          .askReroute) {
        break;
      }
    }
    await settle(tester, 2);
    expect(find.text('Off route. New route?'), findsOneWidget);
    for (final t in ['Yes, reroute', 'Keep my way']) {
      final r = tester.getRect(
        find.ancestor(of: find.text(t), matching: find.byType(SizedBox)).first,
      );
      expect(r.height, greaterThanOrEqualTo(60), reason: t);
    }
    await tester.tap(find.text('Yes, reroute'));
    await settle(tester, 3);
    expect(find.text('Off route. New route?'), findsNothing);
    expect(h.routing.calls, 2);
  });

  testWidgets('rain lock blocks the buttons but the banner stays live', (
    tester,
  ) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    await planAndStart(tester, h);
    await tester.tap(find.text('Rain lock'));
    await settle(tester, 2);
    expect(
      find.textContaining('Map, turns and speed stay live'),
      findsOneWidget,
    );
    // Taps on the panel do nothing.
    await tester.tap(find.text('More'), warnIfMissed: false);
    await settle(tester, 2);
    expect(find.text('End ride'), findsNothing);
    // The banner still updates while locked.
    final ride = FixtureRoute.ride();
    for (final f in ride.take(ride.length ~/ 2)) {
      h.fix(f);
    }
    await tester.pump();
    expect(find.byKey(const ValueKey('turn-banner')), findsOneWidget);
    final t = tester.widget<Text>(find.byKey(const ValueKey('turn-text')));
    expect(t.data, isNot(FixtureRoute.expectedBanners.first));
  });

  testWidgets('swipe up / More opens End ride, Call home, Google Maps', (
    tester,
  ) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    await planAndStart(tester, h);
    await tester.tap(find.text('More'));
    await settle(tester, 5);
    expect(find.text('End ride'), findsOneWidget);
    expect(find.text('Call home'), findsOneWidget);
    expect(find.text('Open in Google Maps'), findsOneWidget);
    await tester.tap(find.text('End ride'));
    await settle(tester, 5);
    expect(find.text('Ready to ride'), findsOneWidget);
  });

  testWidgets('starting before the map is saved warns first', (tester) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    h.net.wifi = false; // mobile data: no automatic download
    h.fix(FixtureRoute.ride().first);
    await tester.pumpWidget(h.app());
    await settle(tester, 3);
    final ctx = tester.element(find.text('Ready to ride'));
    ctx.read<NavigationController>().plan(FixtureRoute.destination);
    await tester.tap(find.byKey(const ValueKey('where-to')));
    await settle(tester, 3);
    await tester.enterText(
      find.byKey(const ValueKey('search-field')),
      'hennur',
    );
    await settle(tester, 5);
    await tester.tap(find.text(FixtureRoute.destinationName).first);
    await settle(tester, 5);
    expect(find.byKey(const ValueKey('pack-download')), findsOneWidget);
    expect(find.textContaining('about'), findsWidgets); // size shown first
    await tester.tap(find.byKey(const ValueKey('start-ride')));
    await settle(tester, 3);
    expect(find.text('Map not saved for offline yet'), findsOneWidget);
    await tester.tap(find.text('Wait'));
    await settle(tester, 3);
    await tester.tap(find.byKey(const ValueKey('pack-download')));
    await settle(tester, 5);
    expect(find.byKey(const ValueKey('pack-done')), findsOneWidget);
  });

  testWidgets('offline search: says so and keeps saved places', (tester) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    await h.store.savePlace(PlacesState.home, FixtureRoute.destination);
    h.fix(FixtureRoute.ride().first);
    h.offline = true;
    await tester.pumpWidget(h.app());
    await settle(tester, 3);
    await tester.tap(find.byKey(const ValueKey('where-to')));
    await settle(tester, 3);
    await tester.enterText(find.byKey(const ValueKey('search-field')), 'nandi');
    await settle(tester, 5);
    expect(find.byKey(const ValueKey('search-error')), findsOneWidget);
    expect(find.textContaining('No connection'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('a planned ride works with no network at all', (tester) async {
    await setSize(tester, const Size(411, 891));
    final h = Harness();
    await planAndStart(tester, h);
    await tester.tap(find.text('More'));
    await settle(tester, 5);
    await tester.tap(find.text('End ride'));
    await settle(tester, 5);
    h.offline = true;
    // Planned ride is listed on Home with its saved map.
    expect(find.textContaining('map saved ✓'), findsOneWidget);
    await tester.tap(find.text(FixtureRoute.destinationName).first);
    await settle(tester, 5);
    await tester.tap(find.byKey(const ValueKey('start-ride')));
    await settle(tester, 5);
    final seen = <String>[];
    for (final f in FixtureRoute.ride()) {
      h.fix(f);
      await tester.pump();
      final t = tester.widget<Text>(find.byKey(const ValueKey('turn-text')));
      if (seen.isEmpty || seen.last != t.data) seen.add(t.data!);
    }
    expect(seen, FixtureRoute.expectedBanners);
  });

  testWidgets('night theme follows sunset', (tester) async {
    final h = Harness();
    await tester.pumpWidget(h.app());
    h.dash.now = DateTime.utc(2026, 12, 20, 15); // 20:30 in Bengaluru
    h.fix(FixtureRoute.ride().first);
    await tester.pump();
    expect(
      tester
          .element(find.text('Ready to ride'))
          .read<DashboardState>()
          .nightMode,
      isTrue,
    );
  });
}

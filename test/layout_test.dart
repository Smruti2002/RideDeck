import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ridedeck/state/dashboard_state.dart';
import 'package:ridedeck/ui/dashboard_screen.dart';

void main() {
  ridingViewTests();
  for (final size in const [
    Size(411, 891),
    Size(891, 411),
    Size(360, 640),
    Size(640, 360),
  ]) {
    testWidgets('dashboard fits $size without overflow', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => DashboardState()..speedKmh = 88,
          child: const MaterialApp(home: DashboardScreen()),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Rain lock'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      // Every tile is on screen.
      for (final t in ['Rain lock', 'Settings', 'Fuel']) {
        final r = tester.getRect(find.text(t));
        expect(
          r.bottom <= size.height && r.right <= size.width,
          isTrue,
          reason: t,
        );
      }
    });
  }
}

void ridingViewTests() {
  for (final size in const [
    Size(411, 891),
    Size(891, 411),
    Size(360, 640),
    Size(640, 360),
  ]) {
    testWidgets('riding view fits $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => DashboardState()
            ..speedKmh = 135
            ..ridingView = true,
          child: const MaterialApp(home: DashboardScreen()),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(find.text('135'), findsOneWidget);
      for (final t in ['Maps', 'Rain lock', 'More']) {
        final r = tester.getRect(find.text(t));
        expect(
          r.bottom <= size.height && r.right <= size.width,
          isTrue,
          reason: t,
        );
      }
    });
  }
}

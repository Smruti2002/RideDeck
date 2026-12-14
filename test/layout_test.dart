import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ridedeck/state/dashboard_state.dart';
import 'package:ridedeck/ui/dashboard_screen.dart';

void main() {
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

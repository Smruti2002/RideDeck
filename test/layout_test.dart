import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ridedeck/state/dashboard_state.dart';
import 'package:ridedeck/ui/dashboard_screen.dart';

import 'harness.dart';

void main() {
  ridingViewTests();
  dialogTests();
  selectAllTest();
  for (final size in const [
    Size(411, 891),
    Size(891, 411),
    Size(360, 640),
    Size(640, 360),
  ]) {
    testWidgets('dashboard fits $size without overflow', (tester) async {
      await setSize(tester, size);
      final h = Harness();
      h.dash.speedKmh = 88;
      await tester.pumpWidget(h.app(home: const DashboardScreen()));
      await settle(tester, 3);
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
      await setSize(tester, size);
      final h = Harness();
      h.dash
        ..speedKmh = 135
        ..ridingView = true;
      await tester.pumpWidget(h.app(home: const DashboardScreen()));
      await settle(tester, 10);
      expect(tester.takeException(), isNull);
      expect(find.text('135'), findsOneWidget);
      for (final t in ['Fuel', 'Tiles', 'Rain lock']) {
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

void dialogTests() {
  testWidgets('dialogs scroll with the keyboard up in landscape', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(891, 411);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => DashboardState(),
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => DashboardScreen.askHome(
                  context,
                  context.read<DashboardState>(),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('OK'), findsOneWidget);
    // With the keyboard (200 px) up, the field and both buttons must sit in
    // the visible area above it.
    for (final f in [
      find.byType(TextField),
      find.text('OK'),
      find.text('Cancel'),
    ]) {
      final r = tester.getRect(f);
      expect(r.bottom <= 411 - 200, isTrue, reason: '$f at $r');
      expect(r.top >= 0, isTrue);
    }
  });
}

void selectAllTest() {
  testWidgets('prefilled prompt text is selected so typing replaces it', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PromptDialog(
            title: 'Where to?',
            hint: 'Place',
            initial: 'Old place',
          ),
        ),
      ),
    );
    await tester.pump();
    final ctl = tester.widget<TextField>(find.byType(TextField)).controller!;
    expect(ctl.selection.start, 0);
    expect(ctl.selection.end, 'Old place'.length);
  });
}

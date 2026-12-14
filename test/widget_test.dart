import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/ui/rain_lock.dart';

void main() {
  testWidgets('rain lock swallows taps; unlock needs a 2 s hold', (
    tester,
  ) async {
    var unlocked = false;
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Center(
                child: ElevatedButton(
                  onPressed: () => tapped = true,
                  child: const Text('tile'),
                ),
              ),
              RainLockOverlay(onUnlock: () => unlocked = true),
            ],
          ),
        ),
      ),
    );

    await tester.tapAt(const Offset(20, 20));
    expect(tapped, isFalse);

    // Short press on the unlock button does nothing.
    final btn = find.text('Rain lock\nHold 2 s to unlock');
    var g = await tester.startGesture(tester.getCenter(btn));
    await tester.pump(const Duration(milliseconds: 500));
    await g.up();
    expect(unlocked, isFalse);

    g = await tester.startGesture(tester.getCenter(btn));
    await tester.pump(const Duration(milliseconds: 2200));
    await g.up();
    expect(unlocked, isTrue);
  });
}

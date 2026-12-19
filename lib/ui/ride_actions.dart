import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/dashboard_state.dart';
import '../state/navigation_state.dart';
import '../state/ride_state.dart';
import '../state/safety_state.dart';
import 'dashboard_screen.dart';
import 'rides_screen.dart';

/// Starting and ending rides, shared by Just ride, the route preview, the
/// riding screen and Home.
class RideActions {
  /// Just ride: the dashboard's riding view, recording.
  static Future<void> justRide(BuildContext context) async {
    final s = context.read<DashboardState>();
    final rides = context.read<RideController>();
    s.enterRidingView();
    if (!rides.active) await rides.start();
    if (!context.mounted) return;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const DashboardScreen()));
  }

  /// Ends navigation and recording, returns to Home and shows the summary.
  static Future<void> end(BuildContext context) async {
    final nav = context.read<NavigationController>();
    final rides = context.read<RideController>();
    final s = context.read<DashboardState>();
    final navigator = Navigator.of(context);
    nav.end();
    s.setRainLock(false);
    s.exitRidingView();
    final safety = context.read<SafetyController>();
    final at = s.lastFix?.point;
    final r = await rides.end();
    final stillTiming = await safety.onRideEnded(at);
    navigator.popUntil((route) => route.isFirst);
    if (stillTiming && navigator.mounted) {
      final stop = await showDialog<bool>(
        context: navigator.context,
        builder: (d) => AlertDialog(
          key: const ValueKey('checkin-stop-ask'),
          title: const Text('Stop the home-safe timer?'),
          content: Text(
            "You ended the ride before ${safety.checkIn?.destinationName ?? 'the destination'}. "
            'If you keep it, your contacts get a text if you are not there in time.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Keep it'),
            ),
            FilledButton(
              key: const ValueKey('checkin-stop-yes'),
              onPressed: () => Navigator.pop(d, true),
              child: const Text("I'm safe, stop it"),
            ),
          ],
        ),
      );
      if (stop ?? false) await safety.imSafe();
    }
    if (r != null && r.stats.distanceM > 50) {
      await navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => RideDetailScreen(ride: r, justEnded: true),
        ),
      );
    }
  }

  static Future<void> togglePause(BuildContext context) async {
    final rides = context.read<RideController>();
    if (rides.paused) {
      await rides.resume();
    } else {
      await rides.pause();
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          rides.paused ? 'Recording paused' : 'Recording again',
          style: const TextStyle(fontSize: 18),
        ),
      ),
    );
  }
}

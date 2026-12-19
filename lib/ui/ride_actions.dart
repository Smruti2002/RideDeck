import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/dashboard_state.dart';
import '../state/navigation_state.dart';
import '../state/ride_state.dart';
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
    final r = await rides.end();
    navigator.popUntil((route) => route.isFirst);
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

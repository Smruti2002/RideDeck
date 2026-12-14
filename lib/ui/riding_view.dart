import 'package:flutter/material.dart';

import '../state/dashboard_state.dart';
import 'dashboard_screen.dart';
import 'speedometer.dart';
import 'tile.dart';

/// Minimal riding view: analog gauge, one line of readouts, music transport,
/// and three big buttons. Everything else lives behind More.
class RidingView extends StatelessWidget {
  const RidingView(this.s, {super.key});
  final DashboardState s;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth > c.maxHeight;
        final gauge = Padding(
          padding: const EdgeInsets.all(8),
          child: Speedometer(speedKmh: s.speedKmh),
        );
        final controls = Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${s.trip.distanceKm.toStringAsFixed(1)} km · ${DashboardScreen.hhmm(s.now)} · ${s.batteryPercent}%',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              _music(),
              const SizedBox(height: 8),
              SizedBox(
                height: 88,
                child: Row(
                  children: [
                    _btn(
                      Icons.navigation,
                      'Maps',
                      () => DashboardScreen.askDestination(context, s),
                    ),
                    const SizedBox(width: 8),
                    _btn(
                      Icons.water_drop,
                      'Rain lock',
                      () => s.setRainLock(true),
                    ),
                    const SizedBox(width: 8),
                    _btn(Icons.apps, 'More', s.exitRidingView),
                  ],
                ),
              ),
            ],
          ),
        );
        return wide
            ? Row(
                children: [
                  Expanded(child: Center(child: gauge)),
                  Expanded(child: controls),
                ],
              )
            : Column(
                children: [
                  Expanded(child: Center(child: gauge)),
                  controls,
                ],
              );
      },
    );
  }

  Widget _btn(IconData icon, String label, VoidCallback onTap) => Expanded(
    child: Tile(
      semanticLabel: label,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 36),
          Text(
            label,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    ),
  );

  Widget _music() {
    if (!s.mediaAccess) {
      return SizedBox(
        height: 72,
        child: Row(
          children: [
            _btn(
              Icons.music_note,
              'Enable music',
              s.bridge.openMediaAccessSettings,
            ),
          ],
        ),
      );
    }
    final m = s.media;
    return Column(
      children: [
        Text(
          m?.title ?? 'Nothing playing',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            IconButton(
              iconSize: 52,
              icon: const Icon(Icons.skip_previous),
              onPressed: () => s.bridge.mediaCommand('previous'),
            ),
            IconButton(
              iconSize: 64,
              icon: Icon(
                m?.playing == true ? Icons.pause_circle : Icons.play_circle,
              ),
              onPressed: () => s.bridge.mediaCommand('playPause'),
            ),
            IconButton(
              iconSize: 52,
              icon: const Icon(Icons.skip_next),
              onPressed: () => s.bridge.mediaCommand('next'),
            ),
          ],
        ),
      ],
    );
  }
}

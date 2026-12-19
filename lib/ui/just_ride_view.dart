import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/fuel/fuel_range.dart';
import '../core/nav/banner_text.dart';
import '../core/nav/camera.dart';
import '../services/navigation_launcher.dart';
import '../state/dashboard_state.dart';
import '../state/garage_state.dart';
import '../state/navigation_state.dart';
import '../state/safety_state.dart';
import 'dashboard_screen.dart';
import 'home_screen.dart';
import '../state/ride_state.dart';
import 'map/map_scene.dart';
import 'ride_actions.dart';
import 'rides_screen.dart' show km;
import 'safety_overlay.dart';
import 'music_panel.dart';
import 'speedometer.dart';
import 'theme.dart';
import 'widgets.dart';

/// "Just ride": no destination. Gauge, a small map with "Where to?", the
/// nearest pump ahead, music and rain lock (Just ride design).
class JustRideView extends StatelessWidget {
  const JustRideView(this.s, {super.key});
  final DashboardState s;

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    final nav = context.watch<NavigationController>();
    final rides = context.watch<RideController>();
    final safety = context.watch<SafetyController>();
    final range =
        safety.range?.rangeKm ?? context.watch<GarageState>().rangeKm();
    final fix = s.lastFix;
    final status = Row(
      children: [
        CircleAvatar(
          radius: 4,
          backgroundColor: s.gps == GpsStatus.ok ? c.ok : Colors.amber,
        ),
        const SizedBox(width: 6),
        if (rides.active) ...[
          _RecChip(paused: rides.paused),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            rides.active
                ? '${km(rides.stats!.distanceM)} km · max ${rides.stats!.maxSpeedKmh.round()}'
                : 'Trip ${s.trip.distanceKm.toStringAsFixed(1)} km · max ${s.trip.maxSpeedKmh.round()}',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: c.sub,
            ),
          ),
        ),
        Text(
          '${DashboardScreen.hhmm(s.now)} · ${s.batteryPercent}%',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: c.sub,
          ),
        ),
      ],
    );
    final gauge = Container(
      decoration: BoxDecoration(
        color: c.tile,
        borderRadius: BorderRadius.circular(24),
      ),
      padding: const EdgeInsets.all(8),
      child: Semantics(
        label: 'Speed. Tap to reset trip',
        child: GestureDetector(
          onLongPress: s.resetTrip,
          child: Speedometer(speedKmh: s.speedKmh),
        ),
      ),
    );
    final scene = MapScene(
      night: s.nightMode,
      camera: FollowCamera(zoom: followZoom(s.speedKmh)),
      bike: fix?.point,
      headingDeg: fix?.headingDeg ?? 0,
      gestures: false,
    );
    final mapTile = ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(
        children: [
          Positioned.fill(
            child: fix == null
                ? Container(color: c.tile)
                : context.read<MapViewBuilder>()(context, scene),
          ),
          const Positioned(
            right: 10,
            bottom: 10,
            child: SosButton(key: ValueKey('just-ride-sos'), size: 56),
          ),
          Positioned(
            left: 10,
            bottom: 10,
            child: FilledButton.icon(
              key: const ValueKey('just-ride-where-to'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 52),
                backgroundColor: c.night ? c.tile : const Color(0xFF201A17),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => HomeScreen.openSearch(context),
              icon: const Icon(Icons.search),
              label: const Text(
                'Where to?',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
    final fuel = nav.fuel;
    final fuelTile = PanelButton(
      key: const ValueKey('just-ride-fuel'),
      semanticLabel: range == null
          ? 'Nearest fuel'
          : 'Nearest fuel. Range about ${range.round()} km',
      color: switch (safety.range?.level) {
        RangeLevel.beyond => const Color(0xFFC62828),
        RangeLevel.low => const Color(0xFFF9A825),
        _ => null,
      },
      onTap: fuel == null
          ? NavigationLauncher.nearestFuel
          : () => HomeScreen.routeTo(context, fuel.place),
      onLongPress: NavigationLauncher.nearestFuel,
      child: FitHeight(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Icon(Icons.local_gas_station, size: 28, color: c.ink),
                const SizedBox(width: 8),
                Text(
                  'Fuel',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: c.ink,
                  ),
                ),
              ],
            ),
            Text(
              fuel == null
                  ? 'Nearest pump'
                  : '${fuel.place.name} · ${formatDistance(fuel.distanceM)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: c.ink,
              ),
            ),
            Text(
              [
                if (range != null) '${range.round()} km range',
                fuel == null ? 'opens Google Maps' : 'ahead · tap to go',
              ].join(' · '),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: c.sub,
              ),
            ),
          ],
        ),
      ),
    );
    final tilesBtn = PanelButton(
      semanticLabel: 'All tiles',
      onTap: s.exitRidingView,
      child: FitHeight(
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.apps, size: 32, color: c.ink),
            Text(
              'Tiles',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w900,
                color: c.ink,
              ),
            ),
          ],
        ),
      ),
    );
    final lockBtn = PanelButton(
      semanticLabel: 'Rain lock',
      onTap: () => s.setRainLock(true),
      child: FitHeight(
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.water_drop, size: 32, color: c.ink),
            Text(
              'Rain lock',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w900,
                color: c.ink,
              ),
            ),
          ],
        ),
      ),
    );
    final end = _HoldToEnd(onEnd: () => RideActions.end(context));

    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth > box.maxHeight;
        if (wide) {
          return Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Expanded(flex: 5, child: gauge),
                const SizedBox(width: 10),
                Expanded(
                  flex: 6,
                  child: Column(
                    children: [
                      status,
                      const SizedBox(height: 8),
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(child: mapTile),
                            const SizedBox(width: 10),
                            Expanded(child: fuelTile),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(flex: 2, child: MusicPanel(s)),
                            const SizedBox(width: 10),
                            Expanded(child: lockBtn),
                            const SizedBox(width: 10),
                            Expanded(child: tilesBtn),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(height: 52, child: end),
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Column(
            children: [
              status,
              const SizedBox(height: 8),
              Expanded(flex: 30, child: gauge),
              const SizedBox(height: 10),
              Expanded(flex: 13, child: mapTile),
              const SizedBox(height: 10),
              Expanded(
                flex: 12,
                child: Row(
                  children: [
                    Expanded(child: fuelTile),
                    const SizedBox(width: 10),
                    Expanded(child: tilesBtn),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                flex: 12,
                child: Row(
                  children: [
                    Expanded(flex: 2, child: MusicPanel(s)),
                    const SizedBox(width: 10),
                    Expanded(child: lockBtn),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(height: 56, child: end),
            ],
          ),
        );
      },
    );
  }
}

/// "Hold to end ride": a 1 second hold, so a wet glove can't end it.
class _HoldToEnd extends StatefulWidget {
  const _HoldToEnd({required this.onEnd});
  final VoidCallback onEnd;

  @override
  State<_HoldToEnd> createState() => _HoldToEndState();
}

class _HoldToEndState extends State<_HoldToEnd> {
  Timer? _t;
  double _p = 0;

  void _down(_) {
    var ticks = 0;
    _t = Timer.periodic(const Duration(milliseconds: 50), (t) {
      ticks++;
      if (ticks >= 20) {
        t.cancel();
        setState(() => _p = 0);
        widget.onEnd();
      } else {
        setState(() => _p = ticks / 20);
      }
    });
  }

  void _up([_]) {
    _t?.cancel();
    setState(() => _p = 0);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    return Semantics(
      button: true,
      label: 'Hold to end ride',
      child: Listener(
        onPointerDown: _down,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: Container(
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: c.ink, width: 2),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: LinearProgressIndicator(
                    value: _p,
                    backgroundColor: Colors.transparent,
                    color: c.route.withValues(alpha: 0.4),
                  ),
                ),
              ),
              Center(
                child: Text(
                  'Hold to end ride',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: c.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "● REC" or "PAUSED"; tap to pause or resume recording.
class _RecChip extends StatelessWidget {
  const _RecChip({required this.paused});
  final bool paused;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: paused
        ? 'Recording paused. Tap to resume'
        : 'Recording. Tap to pause',
    child: InkWell(
      key: const ValueKey('rec-chip'),
      borderRadius: BorderRadius.circular(999),
      onTap: () => RideActions.togglePause(context),
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: paused ? const Color(0xFFF9A825) : const Color(0xFFC62828),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              paused ? Icons.pause : Icons.fiber_manual_record,
              size: 14,
              color: Colors.white,
            ),
            const SizedBox(width: 4),
            Text(
              paused ? 'PAUSED' : 'REC',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

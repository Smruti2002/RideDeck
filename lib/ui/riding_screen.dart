import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/heat_watchdog.dart';
import '../core/nav/banner_text.dart';
import '../core/nav/camera.dart';
import '../services/map/trip_pack.dart';
import '../services/map/trip_pack_manager.dart';
import '../services/navigation_launcher.dart';
import '../state/dashboard_state.dart';
import '../state/navigation_state.dart';
import '../core/fuel/fuel_range.dart';
import '../core/ride/destination.dart';
import '../core/safety/rest_stops.dart';
import '../state/garage_state.dart';
import '../state/ride_state.dart';
import '../state/safety_state.dart';
import 'dashboard_screen.dart';
import 'map/map_scene.dart';
import 'music_panel.dart';
import 'rain_lock.dart';
import 'ride_actions.dart';
import 'safety_overlay.dart';
import 'theme.dart';
import 'turn_banner.dart';
import 'widgets.dart';

/// The screen a rider sees after Start: map with the route, next-turn
/// banner, status chips or one alert, and the control panel. Portrait and
/// landscape use the same zones (see the riding screen design).
class RidingScreen extends StatelessWidget {
  const RidingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<DashboardState>();
    final nav = context.watch<NavigationController>();
    final packs = context.watch<TripPackManager>();
    final c = RideColors.of(context);
    final snap = nav.snapshot;
    final route = nav.route;
    final trip = nav.trip;
    if (snap == null || route == null || trip == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final fix = nav.lastFix;
    final pack = packs.pack(trip.id);
    final rainLock = s.rainLock;
    final moving = s.speedKmh > 10;
    final arrive = DashboardScreen.hhmm(
      s.now.add(Duration(seconds: snap.remainingS.round())),
    );
    final bike = fix == null
        ? route.start
        : (snap.fix.offsetM < 20 ? snap.fix.snapped : fix.point);
    final fuel = nav.fuel;

    final scene = MapScene(
      night: s.nightMode,
      route: route,
      doneAlongM: snap.fix.alongM,
      bike: bike,
      headingDeg: fix?.headingDeg ?? 0,
      camera: FollowCamera(
        zoom: followZoom(s.speedKmh, distanceToTurnM: snap.distanceToNextM),
      ),
      pins: [
        MapPin(route.end, PinKind.destination),
        if (fuel != null) MapPin(fuel.place.point, PinKind.fuel),
      ],
      // A wet glove can't pan the map away while moving or locked.
      gestures: !moving && !rainLock,
    );

    Widget map() => context.read<MapViewBuilder>()(context, scene);

    final rides = context.watch<RideController>();
    final safety = context.watch<SafetyController>();
    final garage = context.watch<GarageState>();
    final chips = _chips(s, nav, pack, c, rides, safety);
    Widget alert() =>
        _AlertSlot(nav: nav, safety: safety, onEnd: () => _end(context));
    final hasAlert =
        nav.askReroute ||
        nav.rerouteError != null ||
        nav.rerouting ||
        nav.arrived ||
        safety.alert != null;
    const sos = SosButton(key: ValueKey('riding-sos'), size: 60);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _openSheet(context);
      },
      child: Scaffold(
        backgroundColor: c.panel,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth > box.maxHeight;
              final banner = TurnBanner(
                snap: snap,
                destinationName: trip.destination.name,
                compact: wide || box.maxHeight < 700,
                note: wide
                    ? ''
                    : '${formatDistance(snap.remainingM)} · $arrive',
              );
              final speed = _SpeedTile(
                speedKmh: s.speedKmh,
                limit: snap.speedLimitKmh,
                big: wide,
                footer: wide
                    ? '$arrive · ${formatDistance(snap.remainingM)} · ${formatDuration(snap.remainingS)}'
                    : null,
              );
              final eta = _EtaTile(
                arrive: arrive,
                remaining: snap.remainingS,
                distance: snap.remainingM,
              );
              final fuelBtn = _FuelButton(
                nav: nav,
                wide: wide,
                rangeKm: safety.range?.rangeKm ?? garage.rangeKm(),
                rangeLevel: safety.range?.level,
              );
              final foodBtn = _FoodButton(nav: nav, safety: safety, wide: wide);
              final moreBtn = PanelButton(
                semanticLabel: 'More: end ride, call home, Google Maps',
                onTap: () => _openSheet(context),
                child: FitHeight(
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.expand_less, size: 34, color: c.ink),
                      Text(
                        'More',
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
              final lock = rainLock
                  ? RainLockOverlay(
                      onUnlock: () => s.setRainLock(false),
                      caption:
                          'Map, turns and speed stay live. Volume keys still work.',
                    )
                  : null;

              if (wide) {
                final left = box.maxWidth * 0.3;
                final right = box.maxWidth * 0.34;
                return Stack(
                  children: [
                    Positioned(
                      left: left,
                      right: right,
                      top: 0,
                      bottom: 0,
                      child: map(),
                    ),
                    Positioned(left: left + 8, bottom: 8, child: sos),
                    Positioned(
                      left: 8,
                      top: 8,
                      bottom: 8,
                      width: left - 8,
                      child: Column(
                        children: [
                          banner,
                          const SizedBox(height: 8),
                          Expanded(child: speed),
                        ],
                      ),
                    ),
                    Positioned(
                      left: left + 8,
                      right: right + 8,
                      top: 8,
                      child: hasAlert ? alert() : chips,
                    ),
                    Positioned(
                      right: 8,
                      top: 8,
                      bottom: 8,
                      width: right - 16,
                      child: Stack(
                        children: [
                          _swipeUp(
                            context,
                            Column(
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      Expanded(child: fuelBtn),
                                      const SizedBox(width: 8),
                                      Expanded(child: foodBtn),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Expanded(child: MusicPanel(s)),
                                const SizedBox(height: 8),
                                Expanded(
                                  child: Row(
                                    children: [
                                      Expanded(child: lockBtn),
                                      const SizedBox(width: 8),
                                      Expanded(child: moreBtn),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ?lock,
                        ],
                      ),
                    ),
                  ],
                );
              }

              final panelH = (box.maxHeight * 0.44).clamp(300.0, 400.0);
              return Stack(
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    bottom: panelH - 24,
                    child: map(),
                  ),
                  Positioned(left: 12, bottom: panelH + 8, child: sos),
                  Positioned(
                    left: 10,
                    right: 10,
                    top: 10,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        banner,
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.topLeft,
                          child: hasAlert ? alert() : chips,
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: panelH,
                    child: _swipeUp(
                      context,
                      Container(
                        decoration: BoxDecoration(
                          color: c.panel,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(28),
                          ),
                          boxShadow: const [
                            BoxShadow(color: Color(0x2E000000), blurRadius: 20),
                          ],
                        ),
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                        child: Stack(
                          children: [
                            Column(
                              children: [
                                Container(
                                  width: 44,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: c.handle,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Expanded(
                                  flex: 10,
                                  child: Row(
                                    children: [
                                      Expanded(child: speed),
                                      const SizedBox(width: 10),
                                      Expanded(child: eta),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Expanded(
                                  flex: 11,
                                  child: Row(
                                    children: [
                                      Expanded(child: fuelBtn),
                                      const SizedBox(width: 10),
                                      Expanded(child: foodBtn),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Expanded(
                                  flex: 11,
                                  child: Row(
                                    children: [
                                      Expanded(flex: 2, child: MusicPanel(s)),
                                      const SizedBox(width: 10),
                                      Expanded(child: lockBtn),
                                      const SizedBox(width: 10),
                                      Expanded(child: moreBtn),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (lock != null)
                              Positioned.fill(
                                top: 0,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(20),
                                  child: lock,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _swipeUp(BuildContext context, Widget child) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onVerticalDragEnd: (d) {
      if ((d.primaryVelocity ?? 0) < -250) _openSheet(context);
    },
    child: child,
  );

  Widget _chips(
    DashboardState s,
    NavigationController nav,
    TripPack? pack,
    RideColors c,
    RideController rides,
    SafetyController safety,
  ) {
    final f = nav.lastFix;
    final gpsOk =
        f != null &&
        s.now.difference(f.time).inSeconds < 6 &&
        f.accuracyM <= 30;
    Color dot(bool ok) => ok ? c.ok : const Color(0xFFF9A825);
    final dest = nav.trip?.destination;
    final sun = nav.snapshot == null || dest == null
        ? null
        : DestinationInfo.compute(
            now: s.now,
            remainingS: nav.snapshot!.remainingS,
            destination: dest.point,
          );
    final items = <(String, Color)>[
      if (rides.active)
        rides.paused
            ? ('Paused', const Color(0xFFF9A825))
            : ('REC', const Color(0xFFC62828)),
      if (safety.checkIn?.active ?? false)
        (
          'Home by ${DashboardScreen.hhmm(safety.checkIn!.deadline)}',
          safety.checkInAsking ? const Color(0xFFC62828) : c.ok,
        ),
      (gpsOk ? 'GPS' : 'GPS weak', dot(gpsOk)),
      if (pack != null)
        pack.isDone
            ? ('Offline map', c.ok)
            : (
                'Map ${(pack.progress * 100).round()}% saved',
                const Color(0xFFF9A825),
              )
      else
        ('No offline map', const Color(0xFFC62828)),
      (
        '${s.batteryPercent}%${s.charging ? ' charging' : ''}',
        dot(s.charging || s.batteryPercent > 20),
      ),
      if (sun != null &&
          sun.margin != null &&
          sun.sunEvent == 'sunset' &&
          sun.margin!.inMinutes < 90)
        (
          sun.describe(s.now, DashboardScreen.hhmm),
          sun.margin!.isNegative
              ? const Color(0xFFC62828)
              : const Color(0xFFF9A825),
        ),
      if (s.heat != HeatLevel.normal)
        (
          'Phone ${s.heat.name}',
          s.heat == HeatLevel.warm
              ? const Color(0xFFF9A825)
              : const Color(0xFFC62828),
        ),
    ];
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (label, color) in items)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: c.chip,
              borderRadius: BorderRadius.circular(999),
              boxShadow: const [
                BoxShadow(color: Color(0x26000000), blurRadius: 6),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(radius: 4, backgroundColor: color),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: c.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  static void _end(BuildContext context) => RideActions.end(context);

  static void _openSheet(BuildContext context) {
    final s = context.read<DashboardState>();
    final nav = context.read<NavigationController>();
    final dest = nav.trip?.destination;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                minTileHeight: 64,
                leading: const Icon(Icons.stop_circle, size: 32),
                title: const Text(
                  'End ride',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                onTap: () {
                  Navigator.pop(sheet);
                  _end(context);
                },
              ),
              Consumer<RideController>(
                builder: (_, rides, _) => !rides.active
                    ? const SizedBox.shrink()
                    : ListTile(
                        minTileHeight: 64,
                        leading: Icon(
                          rides.paused ? Icons.play_arrow : Icons.pause,
                          size: 32,
                        ),
                        title: Text(
                          rides.paused ? 'Resume recording' : 'Pause recording',
                          style: const TextStyle(fontSize: 20),
                        ),
                        onTap: () {
                          Navigator.pop(sheet);
                          RideActions.togglePause(context);
                        },
                      ),
              ),
              Consumer<SafetyController>(
                builder: (_, safety, _) => !(safety.checkIn?.active ?? false)
                    ? const SizedBox.shrink()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ListTile(
                            key: const ValueKey('sheet-extend'),
                            minTileHeight: 64,
                            leading: const Icon(Icons.more_time, size: 32),
                            title: const Text(
                              'Add 30 min to home-safe time',
                              style: TextStyle(fontSize: 20),
                            ),
                            onTap: () {
                              Navigator.pop(sheet);
                              safety.extendCheckIn(const Duration(minutes: 30));
                            },
                          ),
                          ListTile(
                            key: const ValueKey('sheet-safe'),
                            minTileHeight: 64,
                            leading: const Icon(Icons.verified_user, size: 32),
                            title: const Text(
                              "I'm safe, stop the timer",
                              style: TextStyle(fontSize: 20),
                            ),
                            onTap: () {
                              Navigator.pop(sheet);
                              safety.imSafe();
                            },
                          ),
                        ],
                      ),
              ),
              ListTile(
                minTileHeight: 64,
                leading: const Icon(Icons.sos, size: 32),
                title: const Text(
                  'Emergency screen',
                  style: TextStyle(fontSize: 20),
                ),
                onTap: () {
                  Navigator.pop(sheet);
                  context.read<SafetyController>().openEmergency();
                },
              ),
              ListTile(
                minTileHeight: 64,
                leading: const Icon(Icons.call, size: 32),
                title: const Text('Call home', style: TextStyle(fontSize: 20)),
                onTap: () {
                  Navigator.pop(sheet);
                  if (s.homeNumber.isEmpty) {
                    DashboardScreen.askHome(context, s);
                  } else {
                    NavigationLauncher.call(s.homeNumber);
                  }
                },
              ),
              if (dest != null)
                ListTile(
                  minTileHeight: 64,
                  leading: const Icon(Icons.traffic, size: 32),
                  title: const Text(
                    'Open in Google Maps',
                    style: TextStyle(fontSize: 20),
                  ),
                  subtitle: const Text('For live traffic'),
                  onTap: () {
                    Navigator.pop(sheet);
                    NavigationLauncher.navigate(
                      '${dest.point.lat},${dest.point.lng}',
                      s.travelMode,
                    );
                  },
                ),
              ListTile(
                minTileHeight: 64,
                leading: const Icon(Icons.settings, size: 32),
                title: const Text('Settings', style: TextStyle(fontSize: 20)),
                onTap: () {
                  Navigator.pop(sheet);
                  DashboardScreen.showSettings(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SpeedTile extends StatelessWidget {
  const _SpeedTile({
    required this.speedKmh,
    required this.limit,
    this.big = false,
    this.footer,
  });
  final double speedKmh;
  final int? limit;
  final bool big;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    final over = limit != null && speedKmh > limit! + 2;
    return Container(
      decoration: BoxDecoration(
        color: c.tile,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Stack(
        children: [
          Center(
            child: FittedBox(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      speedKmh.round().toString(),
                      key: const ValueKey('ride-speed'),
                      style: TextStyle(
                        fontSize: big ? 96 : 76,
                        fontWeight: FontWeight.w900,
                        height: 0.95,
                        letterSpacing: -2,
                        color: over ? const Color(0xFFD32F2F) : c.ink,
                      ),
                    ),
                    Text(
                      'km/h',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: c.sub,
                      ),
                    ),
                    if (footer != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        footer!,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: c.ink,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (limit != null)
            Positioned(
              top: 8,
              right: 8,
              child: SpeedLimitSign(limit!, size: big ? 40 : 36),
            ),
        ],
      ),
    );
  }
}

class _EtaTile extends StatelessWidget {
  const _EtaTile({
    required this.arrive,
    required this.remaining,
    required this.distance,
  });
  final String arrive;
  final double remaining, distance;

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    final sub = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      color: c.sub,
    );
    return Container(
      decoration: BoxDecoration(
        color: c.tile,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Center(
        child: FittedBox(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  arrive,
                  style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.w900,
                    height: 1,
                    color: c.ink,
                  ),
                ),
                Text('arrive · ${formatDuration(remaining)}', style: sub),
                Text('${formatDistance(distance)} left', style: sub),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows its answer before it's tapped: pump, distance, on route or extra
/// time. One tap adds the stop; tap again within 6 s to undo.
class _FuelButton extends StatefulWidget {
  const _FuelButton({
    required this.nav,
    required this.wide,
    this.rangeKm,
    this.rangeLevel,
  });
  final NavigationController nav;
  final bool wide;
  final double? rangeKm;
  final RangeLevel? rangeLevel;

  @override
  State<_FuelButton> createState() => _FuelButtonState();
}

class _FuelButtonState extends State<_FuelButton> {
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nav = widget.nav;
    final c = RideColors.of(context);
    final f = nav.fuel;
    final set = nav.fuelStopSet;
    final undo = nav.fuelUndoUntil;
    final now = nav.lastFix?.time ?? DateTime.now();
    final undoLeft = undo == null ? 0 : undo.difference(now).inSeconds + 1;
    if (set && undoLeft > 0) {
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _tick?.cancel();
      _tick = null;
    }
    final ink = set ? Colors.white : c.ink;
    final line1 = f == null
        ? 'Looking for pumps'
        : '${f.place.name.isEmpty ? 'Pump' : f.place.name} · ${formatDistance(f.distanceM)}';
    final line2 = set
        ? (undoLeft > 0 ? 'Tap to undo ($undoLeft s)' : 'Stop added')
        : f == null
        ? 'Long-press for Google Maps'
        : f.onRoute
        ? 'on route'
        : '+${(f.extraS / 60).ceil()} min';
    final range = widget.rangeKm;
    final rangeColor = switch (widget.rangeLevel) {
      RangeLevel.beyond => const Color(0xFFC62828),
      RangeLevel.low => const Color(0xFFF9A825),
      _ => null,
    };
    return PanelButton(
      key: const ValueKey('fuel-button'),
      semanticLabel:
          'Fuel: $line1, $line2${range == null ? '' : ', range ${range.round()} km'}',
      color: set ? c.route : rangeColor,
      onTap: f == null && !set ? null : nav.toggleFuelStop,
      onLongPress: NavigationLauncher.nearestFuel,
      child: FitHeight(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Icon(Icons.local_gas_station, size: 28, color: ink),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    set
                        ? 'Stop set'
                        : range == null
                        ? 'Fuel'
                        : 'Fuel · ${range.round()} km',
                    style: TextStyle(
                      fontSize: widget.wide ? 21 : 24,
                      fontWeight: FontWeight.w900,
                      color: ink,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              line1,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            Text(
              line2,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: ink.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Food + WC (SDD): the next good rest stop with a WC badge, its distance
/// and the extra time. One tap adds it; tap again within 6 s to undo.
class _FoodButton extends StatefulWidget {
  const _FoodButton({
    required this.nav,
    required this.safety,
    required this.wide,
  });
  final NavigationController nav;
  final SafetyController safety;
  final bool wide;

  @override
  State<_FoodButton> createState() => _FoodButtonState();
}

class _FoodButtonState extends State<_FoodButton> {
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nav = widget.nav;
    final c = RideColors.of(context);
    final along = nav.snapshot?.fix.alongM ?? 0;
    final stops = widget.safety.restStops;
    final pick = stops.isEmpty ? null : pickFoodStop(stops, along);
    final stop = pick?.stop;
    final set = nav.foodStopSet;
    final undo = nav.foodUndoUntil;
    final now = nav.lastFix?.time ?? DateTime.now();
    final undoLeft = undo == null ? 0 : undo.difference(now).inSeconds + 1;
    if (set && undoLeft > 0) {
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _tick?.cancel();
      _tick = null;
    }
    final ink = set ? Colors.white : c.ink;
    final badge = switch (stop?.washroom) {
      Washroom.confirmed => ' · WC ✓',
      Washroom.likely => ' · WC ?',
      _ => '',
    };
    final line1 = stop == null
        ? (pick?.note ?? 'No stops known yet')
        : '${stop.place.displayName} · ${formatDistance(pick!.aheadM)}';
    final line2 = set
        ? (undoLeft > 0 ? 'Tap to undo ($undoLeft s)' : 'Stop added')
        : stop == null
        ? 'Saved with the offline map'
        : pick!.note ??
              (pick.extraS < 60
                  ? 'on route$badge'
                  : '+${(pick.extraS / 60).ceil()} min$badge');
    return PanelButton(
      key: const ValueKey('food-button'),
      semanticLabel: 'Food and WC: $line1, $line2',
      color: set ? c.route : null,
      onTap: set
          ? () => nav.toggleFoodStop(null)
          : stop == null
          ? null
          : () => nav.toggleFoodStop(stop.place.point),
      child: FitHeight(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Icon(Icons.restaurant, size: 28, color: ink),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    set ? 'Stop set' : 'Food + WC',
                    style: TextStyle(
                      fontSize: widget.wide ? 21 : 24,
                      fontWeight: FontWeight.w900,
                      color: ink,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              line1,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            Text(
              line2,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: ink.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One alert at a time: off route, a failed reroute with the way back to
/// the line, or arrival. Buttons are at least 60 px tall.
class _AlertSlot extends StatelessWidget {
  const _AlertSlot({
    required this.nav,
    required this.safety,
    required this.onEnd,
  });
  final NavigationController nav;
  final SafetyController safety;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    String title, text;
    String? yes, no;
    VoidCallback? onYes, onNo;
    if (nav.arrived) {
      title = "You've arrived";
      text = nav.trip?.destination.name ?? '';
      yes = 'End ride';
      onYes = onEnd;
    } else if (nav.rerouting) {
      title = 'Finding a new route…';
      text = '';
    } else if (nav.askReroute) {
      final away = nav.offRoute.awaySince;
      final secs = away == null || nav.lastFix == null
          ? 10
          : nav.lastFix!.time.difference(away).inSeconds;
      title = 'Off route. New route?';
      text = 'You left the route $secs s ago.';
      yes = 'Yes, reroute';
      no = 'Keep my way';
      onYes = nav.reroute;
      onNo = nav.declineReroute;
    } else if (nav.offRoute.awaySince == null &&
        nav.rerouteError == null &&
        safety.alert == SafetyAlert.range) {
      final r = safety.range!;
      title = r.level == RangeLevel.beyond ? 'Fuel: fill up now' : 'Fuel';
      text = r.warning ?? '';
      if (nav.fuel != null && !nav.fuelStopSet) {
        yes = 'Add fuel stop';
        onYes = () {
          safety.dismissRange();
          nav.toggleFuelStop();
        };
      }
      no = 'OK';
      onNo = safety.dismissRange;
    } else if (nav.offRoute.awaySince == null &&
        nav.rerouteError == null &&
        safety.alert == SafetyAlert.rest) {
      final next = safety.nextRest;
      title = 'Time for a break';
      text = next == null
          ? "You've ridden about 2 hours without a stop."
          : 'Next good stop: ${next.stop!.place.displayName} in '
                '${formatDistance(next.aheadM)}'
                '${next.stop!.washroom == Washroom.confirmed ? ', WC ✓' : ''}.';
      if (next != null && !nav.foodStopSet) {
        yes = 'Stop there';
        onYes = () {
          safety.snoozeBreak();
          nav.toggleFoodStop(next.stop!.place.point);
        };
      }
      no = 'Later';
      onNo = safety.snoozeBreak;
    } else {
      final back = nav.backToRoute;
      title = nav.rerouteError ?? 'Off route';
      text = back == null
          ? ''
          : 'Route is ${formatDistance(back.distanceM)} ${_compass(back.bearing)} of you.';
      no = 'OK';
      onNo = nav.declineReroute;
    }
    return Container(
      key: const ValueKey('alert-slot'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.alert,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: Color(0xFF201A17),
            ),
          ),
          if (text.isNotEmpty)
            Text(
              text,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color(0xFF201A17),
              ),
            ),
          if (yes != null || no != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (yes != null)
                  Expanded(child: _AlertButton(yes, onYes, primary: true)),
                if (yes != null && no != null) const SizedBox(width: 10),
                if (no != null) Expanded(child: _AlertButton(no, onNo)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _compass(double b) {
    const names = [
      'north',
      'north-east',
      'east',
      'south-east',
      'south',
      'south-west',
      'west',
      'north-west',
    ];
    return names[((b + 22.5) % 360 ~/ 45)];
  }
}

class _AlertButton extends StatelessWidget {
  const _AlertButton(this.label, this.onTap, {this.primary = false});
  final String label;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 60,
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: primary
            ? const Color(0xFF201A17)
            : const Color(0x1F201A17),
        foregroundColor: primary ? Colors.white : const Color(0xFF201A17),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
      onPressed: onTap,
      child: Text(label, textAlign: TextAlign.center),
    ),
  );
}

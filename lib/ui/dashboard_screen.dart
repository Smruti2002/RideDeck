import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/heat_watchdog.dart';
import '../core/nav/banner_text.dart';
import '../services/map/trip_pack_manager.dart';
import '../services/navigation_launcher.dart';
import '../state/dashboard_state.dart';
import '../core/fuel/fuel_range.dart';
import '../state/garage_state.dart';
import '../state/navigation_state.dart';
import '../state/safety_state.dart';
import 'app_lock.dart';
import 'garage_screen.dart';
import 'home_screen.dart';
import 'rides_screen.dart';
import 'safety_overlay.dart';
import 'safety_settings_screen.dart';
import 'just_ride_view.dart';
import 'rain_lock.dart';
import 'route_preview_screen.dart';
import 'tile.dart';
import 'widgets.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<DashboardState>();
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                if (s.heat != HeatLevel.normal) _HeatBanner(s.heat),
                if (s.gps != GpsStatus.ok && s.gps != GpsStatus.starting)
                  _GpsBanner(s.gps, onTap: s.fixGps),
                Expanded(
                  child: s.ridingView
                      ? JustRideView(s)
                      : LayoutBuilder(
                          builder: (context, c) {
                            // Fit every tile on screen with no scrolling:
                            // landscape 5 x 2, portrait 2 x 5.
                            final wide = c.maxWidth > c.maxHeight;
                            final cols = wide ? 5 : 2;
                            final tiles = _tiles(context, s);
                            final rows = (tiles.length / cols).ceil();
                            return Padding(
                              padding: const EdgeInsets.all(8),
                              child: Column(
                                children: [
                                  for (var r = 0; r < rows; r++) ...[
                                    if (r > 0) const SizedBox(height: 8),
                                    Expanded(
                                      child: Row(
                                        children: [
                                          for (var k = 0; k < cols; k++) ...[
                                            if (k > 0) const SizedBox(width: 8),
                                            Expanded(
                                              child: r * cols + k < tiles.length
                                                  ? tiles[r * cols + k]
                                                  : const SizedBox.shrink(),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
            if (s.rainLock)
              RainLockOverlay(onUnlock: () => s.setRainLock(false)),
          ],
        ),
      ),
    );
  }

  List<Widget> _tiles(BuildContext context, DashboardState s) {
    return [
      Tile(
        semanticLabel: 'Speed. Tap for riding view',
        onTap: s.enterRidingView,
        child: BigLabel(
          s.speedKmh.round().toString(),
          caption: 'km/h',
          size: 88,
        ),
      ),
      Tile(
        semanticLabel: 'Trip',
        onTap: s.resetTrip,
        child: BigLabel(
          s.trip.distanceKm.toStringAsFixed(1),
          caption: 'km trip · max ${s.trip.maxSpeedKmh.round()}',
        ),
      ),
      Tile(
        semanticLabel: 'Clock and battery',
        color: s.batteryPercent <= 15 && !s.charging
            ? Colors.red.shade200
            : null,
        child: BigLabel(
          hhmm(s.now),
          caption:
              '${s.batteryPercent}% ${s.charging ? 'charging' : 'battery'}',
        ),
      ),
      Tile(
        semanticLabel: 'SOS. Hold 3 seconds to text your contacts',
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SosButton(key: ValueKey('dash-sos'), size: 72),
            SizedBox(height: 4),
            Text(
              'Hold for SOS',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
      _MapTile(s),
      _MusicTile(s),
      Tile(
        semanticLabel: 'Call home',
        onTap: () => s.homeNumber.isEmpty
            ? askHome(context, s)
            : NavigationLauncher.call(s.homeNumber),
        child: const BigLabel('Call home', size: 30),
      ),
      const _FuelTile(),
      Tile(
        semanticLabel: 'Rain lock',
        onTap: () => s.setRainLock(true),
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.water_drop, size: 48),
            Text(
              'Rain lock',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
      Tile(
        semanticLabel: 'Settings',
        onTap: () => showSettings(context),
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.settings, size: 48),
            Text(
              'Settings',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    ];
  }

  static String hhmm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  static Future<String?> prompt(
    BuildContext context,
    String title,
    String hint, {
    String initial = '',
    TextInputType? type,
    bool obscure = false,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => PromptDialog(
        title: title,
        hint: hint,
        initial: initial,
        type: type,
        obscure: obscure,
      ),
    );
  }

  static Future<void> askHome(BuildContext context, DashboardState s) async {
    final n = await prompt(
      context,
      'Home phone number',
      '+91…',
      initial: s.homeNumber,
      type: TextInputType.phone,
    );
    if (n != null) await s.setHomeNumber(n);
  }

  static void showSettings(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => Consumer<DashboardState>(
        builder: (context, s, _) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  title: const Text('Night theme at sunset'),
                  subtitle: const Text(
                    'Switches by itself at sunset and sunrise',
                  ),
                  value: s.autoNight,
                  onChanged: s.setAutoNight,
                ),
                SwitchListTile(
                  title: const Text('Night theme'),
                  value: s.nightMode,
                  onChanged: (_) => s.toggleNight(),
                ),
                Consumer<NavigationController>(
                  builder: (context, nav, _) => SwitchListTile(
                    title: const Text('Reroute without asking'),
                    subtitle: const Text(
                      'Off: the app asks "New route?" when you leave the route',
                    ),
                    value: nav.autoReroute,
                    onChanged: nav.setAutoReroute,
                  ),
                ),
                ListTile(
                  title: const Text('Offline maps'),
                  subtitle: const Text('Saved trip packs and their size'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const OfflineMapsScreen(),
                    ),
                  ),
                ),
                SwitchListTile(
                  title: const Text('Car mode'),
                  subtitle: const Text('Navigation uses driving routes'),
                  value: s.travelMode == TravelMode.car,
                  onChanged: (v) => s.setTravelMode(
                    v ? TravelMode.car : TravelMode.twoWheeler,
                  ),
                ),
                ListTile(
                  title: const Text('Bike and fuel'),
                  subtitle: const Text(
                    'Bike profile, fuel log, service reminders, parking',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const GarageScreen(),
                    ),
                  ),
                ),
                ListTile(
                  key: const ValueKey('open-safety'),
                  title: const Text('Safety'),
                  subtitle: const Text(
                    'Emergency contacts, home-safe check-in, crash SOS, medical ID',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => SafetySettingsScreen.open(context),
                ),
                ListTile(
                  title: const Text('Rides'),
                  subtitle: const Text('History, replay and GPX export'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => RideHistoryScreen.open(context),
                ),
                const _PinTile(),
                ListTile(
                  title: const Text('Home phone number'),
                  subtitle: Text(
                    s.homeNumber.isEmpty ? 'Not set' : s.homeNumber,
                  ),
                  onTap: () => askHome(context, s),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Map tile: the next turn while riding a route, else "Where to?".
/// Nearest fuel, with the fuel range (SDD: amber under 50 km, red when the
/// next pump on the route is out of range).
class _FuelTile extends StatelessWidget {
  const _FuelTile();

  @override
  Widget build(BuildContext context) {
    final safety = context.watch<SafetyController>();
    final garage = context.watch<GarageState>();
    final range = safety.range?.rangeKm ?? garage.rangeKm();
    final level = safety.range?.level;
    return Tile(
      key: const ValueKey('fuel-tile'),
      semanticLabel: range == null
          ? 'Nearest fuel'
          : 'Nearest fuel. Range about ${range.round()} km',
      color: switch (level) {
        RangeLevel.beyond => Colors.red.shade200,
        RangeLevel.low => Colors.amber.shade200,
        _ => null,
      },
      onTap: NavigationLauncher.nearestFuel,
      onLongPress: () => GarageScreen.setTank(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.local_gas_station, size: 48),
          const Text(
            'Fuel',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
          ),
          if (range != null)
            Text(
              '${range.round()} km range',
              key: const ValueKey('fuel-range'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
        ],
      ),
    );
  }
}

class _MapTile extends StatelessWidget {
  const _MapTile(this.s);
  final DashboardState s;

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<NavigationController>();
    final snap = nav.snapshot;
    if (nav.riding && snap != null) {
      return Tile(
        semanticLabel: 'Next turn. Tap for the map',
        onTap: () => RoutePreviewScreen.openRiding(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(turnIcon(snap.next.kind), size: 48),
            Text(
              formatDistance(snap.distanceToNextM),
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900),
            ),
            const Text('tap for map'),
          ],
        ),
      );
    }
    return Tile(
      semanticLabel: 'Map. Where to?',
      onTap: () => HomeScreen.openSearch(context),
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.map, size: 48),
          Text(
            'Map',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
          ),
          Text('where to?'),
        ],
      ),
    );
  }
}

/// Every saved trip pack with its size; delete any of them.
class OfflineMapsScreen extends StatelessWidget {
  const OfflineMapsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final m = context.watch<TripPackManager>();
    final packs = m.packs;
    final total = packs.fold(0, (a, p) => a + p.bytesDone);
    return Scaffold(
      appBar: AppBar(title: const Text('Offline maps')),
      body: packs.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Plan a route and its map is saved here for riding without a signal.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17),
                ),
              ),
            )
          : ListView(
              children: [
                ListTile(title: Text('${formatBytes(total)} in all')),
                for (final p in packs)
                  ListTile(
                    minTileHeight: 64,
                    title: Text(p.name),
                    subtitle: Text(
                      p.isDone
                          ? 'Saved · ${formatBytes(p.bytesDone)}'
                          : '${p.partsDone} of ${p.parts.length} parts · about ${formatBytes(p.estimatedBytes)}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => m.delete(p.id),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _MusicTile extends StatelessWidget {
  const _MusicTile(this.s);
  final DashboardState s;

  @override
  Widget build(BuildContext context) {
    if (!s.mediaAccess) {
      return Tile(
        semanticLabel: 'Enable music controls',
        onTap: s.bridge.openMediaAccessSettings,
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.music_note, size: 48),
            Text(
              'Enable music',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            Text('tap, then allow RideDeck'),
          ],
        ),
      );
    }
    final m = s.media;
    return Tile(
      semanticLabel: 'Music',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            m?.title ?? 'Nothing playing',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          if (m?.artist != null)
            Text(m!.artist!, maxLines: 1, overflow: TextOverflow.ellipsis),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                iconSize: 44,
                icon: const Icon(Icons.skip_previous),
                onPressed: () => s.bridge.mediaCommand('previous'),
              ),
              IconButton(
                iconSize: 52,
                icon: Icon(
                  m?.playing == true ? Icons.pause_circle : Icons.play_circle,
                ),
                onPressed: () => s.bridge.mediaCommand('playPause'),
              ),
              IconButton(
                iconSize: 44,
                icon: const Icon(Icons.skip_next),
                onPressed: () => s.bridge.mediaCommand('next'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeatBanner extends StatelessWidget {
  const _HeatBanner(this.level);
  final HeatLevel level;

  @override
  Widget build(BuildContext context) {
    final (color, text) = switch (level) {
      HeatLevel.warm => (Colors.amber, 'Phone warm: dimmed, GPS slowed'),
      HeatLevel.hot => (
        Colors.deepOrange,
        'PHONE HOT: unplug charger, shade phone',
      ),
      _ => (Colors.red, 'CRITICAL HEAT: stop and let it cool'),
    };
    return Container(
      width: double.infinity,
      color: color,
      padding: const EdgeInsets.all(12),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: Colors.black,
        ),
      ),
    );
  }
}

class _GpsBanner extends StatelessWidget {
  const _GpsBanner(this.status, {required this.onTap});
  final GpsStatus status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = switch (status) {
      GpsStatus.noPermission =>
        'Location permission needed for speed. Tap to allow',
      GpsStatus.deniedForever => 'Location blocked. Tap to open app settings',
      _ => 'Location is off. Tap to open location settings',
    };
    return Material(
      color: Colors.blueGrey,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// Text prompt that stays usable with the keyboard up. On short screens
/// (landscape phones) it drops the title and puts field and buttons on one row
/// so the field is never scrolled out of view.
class PromptDialog extends StatefulWidget {
  const PromptDialog({
    super.key,
    required this.title,
    required this.hint,
    this.initial = '',
    this.type,
    this.obscure = false,
  });

  final String title, hint, initial;
  final TextInputType? type;
  final bool obscure;

  @override
  State<PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<PromptDialog> {
  // Prefilled text starts fully selected, so typing replaces it.
  late final TextEditingController _ctl =
      TextEditingController(text: widget.initial)
        ..selection = TextSelection(
          baseOffset: 0,
          extentOffset: widget.initial.length,
        );

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _ok() => Navigator.pop(context, _ctl.text);
  void _cancel() => Navigator.pop(context);

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 500;
    final field = TextField(
      controller: _ctl,
      autofocus: true,
      keyboardType: widget.type,
      obscureText: widget.obscure,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _ok(),
      decoration: InputDecoration(
        labelText: compact ? widget.title : null,
        hintText: widget.hint,
      ),
    );
    final cancel = TextButton(onPressed: _cancel, child: const Text('Cancel'));
    final ok = FilledButton(onPressed: _ok, child: const Text('OK'));
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: compact
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Expanded(child: field),
                  const SizedBox(width: 8),
                  cancel,
                  const SizedBox(width: 8),
                  ok,
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  field,
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [cancel, const SizedBox(width: 8), ok],
                  ),
                ],
              ),
      ),
    );
  }
}

/// Set or remove the app PIN that guards ride history.
class _PinTile extends StatefulWidget {
  const _PinTile();

  @override
  State<_PinTile> createState() => _PinTileState();
}

class _PinTileState extends State<_PinTile> {
  bool? _has;

  @override
  void initState() {
    super.initState();
    AppLock.hasPin().then((v) {
      if (mounted) setState(() => _has = v);
    });
  }

  @override
  Widget build(BuildContext context) => ListTile(
    title: const Text('App PIN for ride history'),
    subtitle: Text(
      _has == true ? 'On · tap to remove' : 'Off · tap to set a PIN',
    ),
    onTap: () async {
      if (_has == true) {
        if (!await AppLock.check(context)) return;
        await AppLock.clearPin();
      } else {
        if (!context.mounted) return;
        final pin = await DashboardScreen.prompt(
          context,
          'New app PIN',
          '4 or more digits',
          type: TextInputType.number,
          obscure: true,
        );
        if (pin == null || pin.trim().length < 4) return;
        await AppLock.setPin(pin.trim());
      }
      final v = await AppLock.hasPin();
      if (mounted) setState(() => _has = v);
    },
  );
}

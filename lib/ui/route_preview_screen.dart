import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/nav/banner_text.dart';
import '../core/nav/route.dart';
import '../services/map/trip_pack.dart';
import '../services/map/trip_pack_manager.dart';
import '../services/navigation_launcher.dart';
import '../state/dashboard_state.dart';
import '../state/navigation_state.dart';
import '../state/places_state.dart';
import '../state/ride_state.dart';
import '../state/safety_state.dart';
import 'dashboard_screen.dart';
import 'map/map_scene.dart';
import 'map/maplibre_map_view.dart' show boundsOfRoutes;
import 'riding_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// Fastest, Fun and Simple routes with ETA, the offline map status and
/// Start.
class RoutePreviewScreen extends StatelessWidget {
  const RoutePreviewScreen({super.key});

  static void openRiding(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const RidingScreen()));

  Future<void> _start(BuildContext context, TripPack? pack) async {
    final nav = context.read<NavigationController>();
    if (pack == null || !pack.isDone) {
      final go = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Map not saved for offline yet'),
          content: const Text(
            "Parts of the route won't show without a signal. The route line "
            'and turns still work.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Wait'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Start anyway'),
            ),
          ],
        ),
      );
      if (go != true || !context.mounted) return;
    }
    final safety = context.read<SafetyController>();
    final trip = nav.trip;
    var checkIn = safety.canCheckIn && trip != null;
    if (checkIn && safety.checkInMode == CheckInMode.ask) {
      final by = DashboardScreen.hhmm(
        DateTime.now().add(
          Duration(
            seconds: trip.route.durationS.round(),
            minutes: safety.bufferMin,
          ),
        ),
      );
      checkIn =
          await showDialog<bool>(
            context: context,
            builder: (d) => AlertDialog(
              key: const ValueKey('checkin-start-ask'),
              title: const Text('Start the home-safe timer?'),
              content: Text(
                'If you are not at ${trip.destination.name} by $by, '
                'RideDeck asks if you are OK, then texts your contacts.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(d, false),
                  child: const Text('Not this ride'),
                ),
                FilledButton(
                  key: const ValueKey('checkin-start-yes'),
                  onPressed: () => Navigator.pop(d, true),
                  child: const Text('Start timer'),
                ),
              ],
            ),
          ) ??
          false;
      if (!context.mounted) return;
    }
    nav.start();
    if (checkIn && trip != null) {
      safety.startCheckIn(
        destinationName: trip.destination.name,
        destination: trip.destination.point,
        etaS: trip.route.durationS,
      );
    }
    final rides = context.read<RideController>();
    if (!rides.active) {
      await rides.start(
        destinationName: nav.trip?.destination.name,
        destination: nav.trip?.destination.point,
      );
    }
    if (!context.mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const RidingScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    final nav = context.watch<NavigationController>();
    final packs = context.watch<TripPackManager>();
    final s = context.watch<DashboardState>();
    final trip = nav.trip;

    if (trip == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: nav.planning
                ? const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('Finding routes…', style: TextStyle(fontSize: 18)),
                    ],
                  )
                : Text(
                    nav.planError ?? 'No route',
                    key: const ValueKey('plan-error'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 18),
                  ),
          ),
        ),
      );
    }

    final route = trip.route;
    final pack = packs.pack(trip.id);
    final arrive = DashboardScreen.hhmm(
      s.now.add(Duration(seconds: route.durationS.round())),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth > box.maxHeight;
        final scene = MapScene(
          night: s.nightMode,
          camera: FitCamera(boundsOfRoutes(trip.routes.values)),
          route: route,
          alternatives: [
            for (final r in trip.routes.values)
              if (!identical(r, route)) r,
          ],
          bike: nav.lastFix?.point,
          pins: [
            MapPin(route.start, PinKind.start),
            MapPin(route.end, PinKind.destination),
          ],
        );
        final map = context.read<MapViewBuilder>()(context, scene);
        final sheet = _Sheet(
          arrive: arrive,
          pack: pack,
          onStart: () => _start(context, pack),
        );
        final back = Padding(
          padding: const EdgeInsets.all(16),
          child: IconButton.filled(
            tooltip: 'Back',
            style: IconButton.styleFrom(
              minimumSize: const Size(52, 52),
              backgroundColor: c.card,
              foregroundColor: c.ink,
            ),
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back),
          ),
        );
        return Scaffold(
          body: wide
              ? Row(
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Positioned.fill(child: map),
                          Positioned(
                            left: 0,
                            top: 0,
                            child: SafeArea(child: back),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: box.maxWidth * 0.45,
                      child: SafeArea(child: sheet),
                    ),
                  ],
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: box.maxHeight * 0.45 + 28,
                      child: map,
                    ),
                    Positioned(left: 0, top: 0, child: SafeArea(child: back)),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      top: box.maxHeight * 0.45,
                      child: Container(
                        decoration: BoxDecoration(
                          color: c.panel,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(28),
                          ),
                          boxShadow: const [
                            BoxShadow(color: Color(0x26000000), blurRadius: 20),
                          ],
                        ),
                        child: SafeArea(top: false, child: sheet),
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.arrive,
    required this.pack,
    required this.onStart,
  });
  final String arrive;
  final TripPack? pack;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    final nav = context.read<NavigationController>();
    final places = context.watch<PlacesState>();
    final s = context.read<DashboardState>();
    final t = nav.trip!;
    final route = t.route;
    final dest = t.destination;
    final saved = places.isSaved(dest);
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
            children: [
              Text(
                dest.name,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: c.ink,
                ),
              ),
              Text(
                'Arrive $arrive · ${formatDistance(route.distanceM)}',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.sub,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 96,
                child: Row(
                  children: [
                    for (final style in RouteStyle.values) ...[
                      if (style != RouteStyle.values.first)
                        const SizedBox(width: 8),
                      Expanded(
                        child: _StyleButton(
                          style: style,
                          route: t.routes[style],
                          selected: t.selected == style,
                          onTap: () => nav.selectStyle(style),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              CardBox(
                child: Column(
                  children: [
                    _PackRow(pack: pack),
                    _Row(
                      icon: saved ? Icons.star : Icons.star_outline,
                      text: saved ? 'Saved place' : 'Save this place',
                      onTap: saved ? null : () => places.addFavourite(dest),
                    ),
                    _Row(
                      icon: Icons.traffic,
                      text: 'Open in Google Maps for live traffic',
                      last: true,
                      onTap: () => NavigationLauncher.navigate(
                        '${dest.point.lat},${dest.point.lng}',
                        s.travelMode,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: FilledButton.icon(
            key: const ValueKey('start-ride'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(68),
              backgroundColor: c.route,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            onPressed: onStart,
            icon: const Icon(Icons.two_wheeler, size: 28),
            label: Text(
              pack?.isDone == true ? 'Start ride · map saved ✓' : 'Start ride',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
          ),
        ),
      ],
    );
  }
}

class _StyleButton extends StatelessWidget {
  const _StyleButton({
    required this.style,
    required this.route,
    required this.selected,
    required this.onTap,
  });
  final RouteStyle style;
  final PlannedRoute? route;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    final r = route;
    final ink = selected ? Colors.white : c.ink;
    return Material(
      color: selected ? c.route : c.tile,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: selected ? BorderSide(color: c.ink, width: 3) : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: r == null ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  style.label,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: ink,
                  ),
                ),
                Text(
                  r == null ? '—' : formatDuration(r.durationS),
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: ink,
                  ),
                ),
                Text(
                  r == null ? 'none' : formatDistance(r.distanceM),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.text,
    this.onTap,
    this.trailing,
    this.last = false,
    this.color,
  });
  final IconData icon;
  final String text;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool last;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: c.tile)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 22, color: color ?? c.ink),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: c.ink,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// "Map saved for offline · 9 MB ✓", a progress bar while it downloads, or
/// a button showing the size before a download on mobile data.
class _PackRow extends StatelessWidget {
  const _PackRow({required this.pack});
  final TripPack? pack;

  Future<void> _download(BuildContext context, TripPack p) async {
    final m = context.read<TripPackManager>();
    if (await m.lowStorageFor(p)) {
      if (!context.mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Phone storage is low'),
          content: const Text(
            'This download would leave less than 500 MB free.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Download anyway'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    await m.downloadNext(p.id);
  }

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    final p = pack;
    if (p == null) {
      return const _Row(
        icon: Icons.download,
        text: 'Working out the offline map…',
      );
    }
    final size = formatBytes(p.estimatedBytes);
    final multi = p.parts.length > 1;
    final next = p.nextPart;
    switch (p.status) {
      case PackStatus.done:
        return _Row(
          icon: Icons.download_done,
          color: c.ok,
          text:
              'Map saved for offline · ${formatBytes(p.bytesDone > 0 ? p.bytesDone : p.estimatedBytes)}',
          trailing: Icon(
            Icons.check,
            color: c.ok,
            key: const ValueKey('pack-done'),
          ),
        );
      case PackStatus.downloading:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                multi
                    ? 'Saving map part ${(next?.index ?? 0) + 1} of ${p.parts.length} · ${(p.progress * 100).round()}%'
                    : 'Saving map for offline · ${(p.progress * 100).round()}% of $size',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: c.ink,
                ),
              ),
              const SizedBox(height: 6),
              LinearProgressIndicator(value: p.progress, minHeight: 8),
            ],
          ),
        );
      case PackStatus.failed:
      case PackStatus.partial:
      case PackStatus.notStarted:
        final failed = p.status == PackStatus.failed;
        final label = failed
            ? 'Download stopped. Retry'
            : multi
            ? 'Save map part ${(next?.index ?? 0) + 1} of ${p.parts.length} · ${formatBytes(next?.estimatedBytes ?? 0)}'
            : 'Save map for offline · about $size';
        return _Row(
          icon: failed ? Icons.sync_problem : Icons.download,
          text: label,
          onTap: () => _download(context, p),
          trailing: FilledButton(
            key: const ValueKey('pack-download'),
            onPressed: () => _download(context, p),
            child: Text(failed ? 'Retry' : 'Download'),
          ),
        );
    }
  }
}

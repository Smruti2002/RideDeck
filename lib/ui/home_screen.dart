import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/nav/banner_text.dart';
import '../core/nav/route.dart';
import '../services/map/place_store.dart';
import '../services/map/trip_pack.dart';
import '../services/map/trip_pack_manager.dart';
import '../state/dashboard_state.dart';
import '../state/navigation_state.dart';
import '../state/places_state.dart';
import 'dashboard_screen.dart';
import 'route_preview_screen.dart';
import 'search_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// "Ready to ride": search, saved places, Just ride, and planned rides with
/// their offline maps.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static Future<void> routeTo(BuildContext context, Place p) async {
    final nav = context.read<NavigationController>();
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const RoutePreviewScreen()));
    await nav.plan(p);
  }

  static void openSearch(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const SearchScreen()));

  static void justRide(BuildContext context) {
    final s = context.read<DashboardState>();
    s.enterRidingView();
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const DashboardScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    final places = context.watch<PlacesState>();
    final nav = context.watch<NavigationController>();
    final packs = context.watch<TripPackManager>();
    final s = context.watch<DashboardState>();
    final home = places.homePlace, work = places.workPlace;

    Widget savedChip(String label, IconData icon, Place? p, String key) =>
        PillButton(
          icon: icon,
          label: label,
          onTap: p == null
              ? () => openSearch(context)
              : () => routeTo(context, p),
          onLongPress: p == null ? null : () => places.remove(key),
        );

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Ready to ride',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: c.ink,
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  iconSize: 26,
                  tooltip: 'Settings',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(52, 52),
                    backgroundColor: c.tile,
                  ),
                  onPressed: () => DashboardScreen.showSettings(context),
                  icon: Icon(Icons.tune, color: c.ink),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Material(
              color: c.card,
              elevation: 1,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                key: const ValueKey('where-to'),
                borderRadius: BorderRadius.circular(20),
                onTap: () => openSearch(context),
                child: SizedBox(
                  height: 64,
                  child: Row(
                    children: [
                      const SizedBox(width: 18),
                      Icon(Icons.search, size: 26, color: c.ink),
                      const SizedBox(width: 12),
                      Text(
                        'Where to?',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: c.sub,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  savedChip(
                    home == null ? 'Set Home' : 'Home',
                    Icons.home_outlined,
                    home,
                    PlacesState.home,
                  ),
                  const SizedBox(width: 8),
                  savedChip(
                    work == null ? 'Set Work' : 'Work',
                    Icons.work_outline,
                    work,
                    PlacesState.work,
                  ),
                  for (final f in places.favourites) ...[
                    const SizedBox(width: 8),
                    savedChip(f.value.name, Icons.star_outline, f.value, f.key),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 96,
              child: Row(
                children: [
                  Expanded(
                    child: _BigAction(
                      key: const ValueKey('just-ride'),
                      title: 'Just ride',
                      subtitle: 'No destination',
                      color: c.route,
                      onTap: () => justRide(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _BigAction(
                      title: 'Group ride',
                      subtitle: 'Coming in M3',
                      color: c.night ? c.tile : const Color(0xFF201A17),
                      onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Group rides arrive in a later update'),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (nav.riding) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(60),
                  backgroundColor: c.route,
                ),
                onPressed: () => RoutePreviewScreen.openRiding(context),
                icon: const Icon(Icons.navigation),
                label: Text(
                  'Back to ride: ${nav.trip?.destination.name ?? ''}',
                  style: const TextStyle(fontSize: 18),
                ),
              ),
            ],
            if (nav.savedTrips.isNotEmpty) ...[
              const SizedBox(height: 8),
              const SectionLabel('Planned rides · work offline'),
              CardBox(
                child: Column(
                  children: [
                    for (final (i, t) in nav.savedTrips.take(5).indexed)
                      _TripRow(
                        trip: t,
                        pack: packs.pack(t.id),
                        last: i == nav.savedTrips.take(5).length - 1,
                        onTap: () {
                          nav.open(t);
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const RoutePreviewScreen(),
                            ),
                          );
                        },
                        onDelete: () => nav.removeTrip(t.id),
                      ),
                  ],
                ),
              ),
            ],
            if (places.recents.isNotEmpty) ...[
              const SizedBox(height: 8),
              const SectionLabel('Recent'),
              CardBox(
                child: Column(
                  children: [
                    for (final (i, p) in places.recents.take(4).indexed)
                      PlaceRow(
                        icon: Icons.history,
                        title: p.name,
                        subtitle: p.detail,
                        divider: i < places.recents.take(4).length - 1,
                        onTap: () => routeTo(context, p),
                      ),
                  ],
                ),
              ),
            ],
            if (s.gps != GpsStatus.ok && s.gps != GpsStatus.starting) ...[
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: s.fixGps,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
                child: const Text(
                  'Location is off. Tap to turn it on',
                  style: TextStyle(fontSize: 17),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BigAction extends StatelessWidget {
  const _BigAction({
    super.key,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });
  final String title, subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    borderRadius: BorderRadius.circular(20),
    child: InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFE9DDD3),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _TripRow extends StatelessWidget {
  const _TripRow({
    required this.trip,
    required this.pack,
    required this.last,
    required this.onTap,
    required this.onDelete,
  });
  final PlannedTrip trip;
  final TripPack? pack;
  final bool last;
  final VoidCallback onTap, onDelete;

  @override
  Widget build(BuildContext context) {
    final r = trip.route;
    final p = pack;
    final packText = p == null
        ? 'no offline map'
        : switch (p.status) {
            PackStatus.done => 'map saved ✓',
            PackStatus.downloading =>
              'saving map ${(p.progress * 100).round()}%',
            PackStatus.partial =>
              'map part ${p.partsDone} of ${p.parts.length}',
            PackStatus.failed => 'map download stopped',
            PackStatus.notStarted =>
              'map not saved · ${formatBytes(p.estimatedBytes)}',
          };
    return PlaceRow(
      icon: Icons.route,
      title: trip.destination.name,
      subtitle:
          '${trip.selected.label} · ${formatDistance(r.distanceM)} · $packText',
      divider: !last,
      onTap: onTap,
      onLongPress: () => showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('Delete ${trip.destination.name}?'),
          content: const Text('The route and its offline map are removed.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(d);
                onDelete();
              },
              child: const Text('Delete'),
            ),
          ],
        ),
      ),
    );
  }
}

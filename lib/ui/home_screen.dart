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
import '../state/garage_state.dart';
import '../state/ride_state.dart';
import 'dashboard_screen.dart';
import 'garage_screen.dart';
import 'ride_actions.dart';
import 'rides_screen.dart';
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

  static Future<void> justRide(BuildContext context) =>
      RideActions.justRide(context);

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    final places = context.watch<PlacesState>();
    final nav = context.watch<NavigationController>();
    final packs = context.watch<TripPackManager>();
    final s = context.watch<DashboardState>();
    final rides = context.watch<RideController>();
    final garage = context.watch<GarageState>();
    final home = places.homePlace, work = places.workPlace;
    final due = garage.dueReminders;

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
            if (s.screenLockHint) ...[
              const SizedBox(height: 12),
              _ResumeCard(
                key: const ValueKey('screen-lock-hint'),
                title: 'This phone has no screen lock',
                text:
                    'Anyone who picks it up can see your rides and Home. Set a '
                    'screen lock, or an app PIN for ride history in Settings.',
                yes: 'Set screen lock',
                no: 'Not now',
                onYes: () {
                  s.bridge.openSecuritySettings();
                  s.dismissScreenLockHint();
                },
                onNo: s.dismissScreenLockHint,
              ),
            ],
            if (rides.resumable != null && !rides.active) ...[
              const SizedBox(height: 12),
              _ResumeCard(
                key: const ValueKey('resume-ride'),
                title: 'Tap to resume your ride',
                text:
                    'RideDeck was closed during a ride (${km(rides.resumable!.stats.distanceM)} km so far).',
                yes: 'Resume',
                no: 'Save as is',
                onYes: () async {
                  await rides.resumeUnfinished();
                  if (context.mounted) await justRide(context);
                },
                onNo: rides.closeUnfinished,
              ),
            ],
            if (rides.active && !nav.riding) ...[
              const SizedBox(height: 12),
              _ResumeCard(
                key: const ValueKey('ride-recording'),
                title: rides.paused ? 'Ride paused' : 'Ride recording',
                text:
                    '${km(rides.stats!.distanceM)} km · ${span(rides.stats!.totalS)}',
                yes: 'Back to ride',
                no: 'End ride',
                onYes: () => justRide(context),
                onNo: () => RideActions.end(context),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _HomeButton(
                    key: const ValueKey('open-rides'),
                    icon: Icons.history,
                    label: 'Rides',
                    onTap: () => RideHistoryScreen.open(context),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _HomeButton(
                    key: const ValueKey('open-garage'),
                    icon: due.isEmpty
                        ? Icons.local_gas_station_outlined
                        : Icons.warning_amber,
                    label: due.isEmpty ? 'Bike and fuel' : 'Service due',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const GarageScreen(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (garage.parking != null && !rides.active) ...[
              const SizedBox(height: 8),
              CardBox(
                child: ParkingRow(
                  spot: garage.parking!,
                  here: s.lastFix?.point,
                ),
              ),
            ],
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

/// A card with a question and two big buttons (resume a ride, recording).
class _ResumeCard extends StatelessWidget {
  const _ResumeCard({
    super.key,
    required this.title,
    required this.text,
    required this.yes,
    required this.no,
    required this.onYes,
    required this.onNo,
  });
  final String title, text, yes, no;
  final VoidCallback onYes, onNo;

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.alert,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: Color(0xFF201A17),
            ),
          ),
          Text(
            text,
            style: const TextStyle(fontSize: 15, color: Color(0xFF201A17)),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    backgroundColor: const Color(0xFF201A17),
                  ),
                  onPressed: onYes,
                  child: Text(yes, style: const TextStyle(fontSize: 17)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    foregroundColor: const Color(0xFF201A17),
                  ),
                  onPressed: onNo,
                  child: Text(no, style: const TextStyle(fontSize: 17)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Full-width rounded button with an icon (Rides, Bike and fuel).
class _HomeButton extends StatelessWidget {
  const _HomeButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    return Material(
      color: c.card,
      elevation: 1,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Icon(icon, size: 22, color: c.ink),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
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

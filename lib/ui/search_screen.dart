import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/geo.dart';
import '../core/nav/banner_text.dart';
import '../core/nav/route.dart';
import '../core/nav/suggest_debouncer.dart';
import '../services/map/map_services.dart';
import '../services/map/proxy_client.dart';
import '../state/navigation_state.dart';
import '../state/places_state.dart';
import 'home_screen.dart';
import 'map/map_scene.dart';
import 'theme.dart';
import 'widgets.dart';

/// Search with suggestions as you type, nearby categories, and saved and
/// recent places that work offline.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _ctl = TextEditingController();
  late final SuggestDebouncer<Place> _debounce;
  List<Place> _results = const [];
  String? _error;
  String _heading = 'Suggestions near you';
  bool _loading = false;

  GeoPoint? get _near => context.read<NavigationController>().lastFix?.point;

  @override
  void initState() {
    super.initState();
    final search = context.read<SearchService>();
    _debounce = SuggestDebouncer<Place>(
      fetch: (q) {
        if (mounted) setState(() => _loading = true);
        return search.suggest(q, near: _near);
      },
      onResults: (q, r) {
        if (!mounted) return;
        setState(() {
          _results = r;
          _error = null;
          _loading = false;
          _heading = 'Suggestions near you';
        });
      },
      onError: (q, e) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = e is ProxyException
              ? (e.kind == ProxyFailure.offline
                    ? 'No connection. Saved and recent places still work, or drop a pin on the map.'
                    : e.riderMessage)
              : 'Search is not working right now';
        });
      },
    );
  }

  @override
  void dispose() {
    _debounce.dispose();
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _category(PlaceKind kind, String label) async {
    final near = _near;
    if (near == null) {
      setState(() => _error = 'Waiting for GPS');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _heading = '$label near you';
    });
    try {
      final r = await context.read<SearchService>().nearby(kind, near);
      if (mounted) setState(() => _results = r);
    } on ProxyException catch (e) {
      if (mounted) setState(() => _error = e.riderMessage);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? _dist(Place p) {
    final n = _near;
    return n == null ? null : formatDistance(distanceM(n, p.point));
  }

  void _pick(Place p) => HomeScreen.routeTo(context, p);

  Future<void> _saveSheet(Place p) async {
    final places = context.read<PlacesState>();
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (label, icon, key) in [
              ('Save as Home', Icons.home_outlined, PlacesState.home),
              ('Save as Work', Icons.work_outline, PlacesState.work),
            ])
              ListTile(
                minTileHeight: 60,
                leading: Icon(icon),
                title: Text(label, style: const TextStyle(fontSize: 18)),
                onTap: () {
                  places.save(key, p);
                  Navigator.pop(sheet);
                },
              ),
            ListTile(
              minTileHeight: 60,
              leading: const Icon(Icons.star_outline),
              title: const Text(
                'Add to favourites',
                style: TextStyle(fontSize: 18),
              ),
              onTap: () {
                places.addFavourite(p);
                Navigator.pop(sheet);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    final places = context.watch<PlacesState>();
    final saved = <(String, IconData, Place)>[
      if (places.homePlace != null)
        ('Home', Icons.home_outlined, places.homePlace!),
      if (places.workPlace != null)
        ('Work', Icons.work_outline, places.workPlace!),
      for (final f in places.favourites)
        (f.value.name, Icons.star_outline, f.value),
      for (final r in places.recents) (r.name, Icons.history, r),
    ];
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Row(
              children: [
                IconButton.filledTonal(
                  tooltip: 'Back',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(52, 52),
                    backgroundColor: c.tile,
                  ),
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.arrow_back, color: c.ink),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    key: const ValueKey('search-field'),
                    controller: _ctl,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    onChanged: (t) {
                      setState(() {});
                      _debounce.textChanged(t);
                    },
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: c.ink,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Search for a place',
                      filled: true,
                      fillColor: c.card,
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _ctl.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear',
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                _ctl.clear();
                                _debounce.textChanged('');
                                setState(() {});
                              },
                            ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 18),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide(color: c.ink, width: 3),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide(color: c.ink, width: 3),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  PillButton(
                    icon: Icons.local_gas_station,
                    label: 'Fuel',
                    onTap: () => _category(PlaceKind.fuel, 'Fuel'),
                  ),
                  const SizedBox(width: 8),
                  PillButton(
                    icon: Icons.local_hospital,
                    label: 'Hospital',
                    onTap: () => _category(PlaceKind.hospital, 'Hospitals'),
                  ),
                  const SizedBox(width: 8),
                  PillButton(
                    icon: Icons.push_pin,
                    label: 'Drop a pin',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const PinDropScreen(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: LinearProgressIndicator(),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  key: const ValueKey('search-error'),
                  style: TextStyle(fontSize: 16, color: c.sub),
                ),
              ),
            if (_results.isNotEmpty) ...[
              const SizedBox(height: 8),
              SectionLabel(_heading),
              CardBox(
                child: Column(
                  children: [
                    for (final (i, p) in _results.indexed)
                      PlaceRow(
                        icon: placeIcon(p.kind),
                        title: p.name,
                        subtitle: p.detail,
                        trailing: _dist(p),
                        divider: i < _results.length - 1,
                        onTap: () => _pick(p),
                        onLongPress: () => _saveSheet(p),
                      ),
                  ],
                ),
              ),
            ],
            if (saved.isNotEmpty) ...[
              const SizedBox(height: 8),
              const SectionLabel('Saved and recent · work offline'),
              CardBox(
                child: Column(
                  children: [
                    for (final (i, (label, icon, p)) in saved.indexed)
                      PlaceRow(
                        icon: icon,
                        title: label,
                        subtitle: label == p.name ? p.detail : p.name,
                        trailing: _dist(p),
                        divider: i < saved.length - 1,
                        onTap: () => _pick(p),
                        onLongPress: () => _saveSheet(p),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'Long-press a place to save it as Home, Work or a favourite.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: c.sub),
            ),
          ],
        ),
      ),
    );
  }
}

/// Long-press the map to drop a pin and route there. Works offline with a
/// saved map; the pin gets a name only when online.
class PinDropScreen extends StatefulWidget {
  const PinDropScreen({super.key});

  @override
  State<PinDropScreen> createState() => _PinDropScreenState();
}

class _PinDropScreenState extends State<PinDropScreen> {
  Place? _pin;

  Future<void> _drop(GeoPoint p) async {
    setState(
      () => _pin = Place(name: 'Dropped pin', point: p, kind: PlaceKind.pin),
    );
    try {
      final named = await context.read<SearchService>().reverse(p);
      if (named != null && mounted) {
        setState(
          () => _pin = Place(
            name: named.name,
            detail: named.detail,
            point: p,
            kind: PlaceKind.pin,
          ),
        );
      }
    } catch (_) {
      // Offline: keep "Dropped pin".
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = RideColors.of(context);
    final nav = context.watch<NavigationController>();
    final night = Theme.of(context).brightness == Brightness.dark;
    final here = nav.lastFix?.point ?? const GeoPoint(12.9716, 77.5946);
    final pin = _pin;
    final scene = MapScene(
      night: night,
      camera: CenterCamera(here, zoom: 14),
      bike: nav.lastFix?.point,
      pins: [if (pin != null) MapPin(pin.point, PinKind.pin)],
    );
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: context.read<MapViewBuilder>()(
              context,
              scene,
              onLongPress: _drop,
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  IconButton.filled(
                    tooltip: 'Back',
                    style: IconButton.styleFrom(
                      minimumSize: const Size(52, 52),
                      backgroundColor: c.card,
                      foregroundColor: c.ink,
                    ),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: CardBox(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        pin == null
                            ? 'Long-press the map to drop a pin'
                            : pin.name,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: c.ink,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (pin != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 24,
              child: SafeArea(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(64),
                    backgroundColor: c.route,
                  ),
                  onPressed: () => HomeScreen.routeTo(context, pin),
                  icon: const Icon(Icons.directions),
                  label: const Text(
                    'Route here',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

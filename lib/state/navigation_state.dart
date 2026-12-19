import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/fix.dart';
import '../core/geo.dart';
import '../core/nav/off_route.dart';
import '../core/nav/route.dart';
import '../core/nav/route_progress.dart';
import '../services/map/map_services.dart';
import '../services/map/place_store.dart';
import '../services/map/proxy_client.dart';
import '../services/map/trip_pack_manager.dart';

/// The pump the Fuel button points to.
class FuelPick {
  const FuelPick({
    required this.place,
    required this.distanceM,
    required this.onRoute,
    required this.extraS,
  });
  final Place place;
  final double distanceM;
  final bool onRoute;
  final double extraS;
}

/// Planning and riding a route: route preview, the riding screen's banner,
/// off-route prompts and the fuel stop.
class NavigationController extends ChangeNotifier {
  NavigationController({
    required this.search,
    required this.routing,
    required this.store,
    required this.packs,
    required Stream<Fix> fixes,
    required this.profile,
    this.speak,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _fixSub = fixes.listen(onFix);
  }

  final SearchService search;
  final RoutingService routing;
  final PlaceStore store;
  final TripPackManager packs;

  /// Valhalla costing for the current travel mode.
  final RouteProfile Function() profile;

  /// Speaks an alert through the phone (and the helmet, if paired).
  final Future<void> Function(String text)? speak;
  final DateTime Function() _clock;
  late final StreamSubscription<Fix> _fixSub;

  SharedPreferences? _prefs;

  // --- planning ---
  PlannedTrip? trip;
  bool planning = false;
  String? planError;
  List<PlannedTrip> savedTrips = [];

  // --- riding ---
  bool riding = false;
  RouteFollower? _follower;
  NavSnapshot? snapshot;
  bool arrived = false;
  final OffRouteDetector offRoute = OffRouteDetector();
  Fix? lastFix;

  /// The "New route?" alert is showing.
  bool askReroute = false;
  bool rerouting = false;

  /// Shown in the alert slot when a reroute failed (usually no signal).
  String? rerouteError;

  /// Reroute by itself instead of asking (Settings).
  bool autoReroute = false;

  // --- fuel ---
  FuelPick? fuel;
  bool fuelStopSet = false;
  DateTime? fuelUndoUntil;
  PlannedRoute? _routeBeforeFuel;
  DateTime? _fuelCheckedAt;
  GeoPoint? _fuelCheckedNear;
  static const fuelUndoWindow = Duration(seconds: 6);

  // --- food + WC stop (M2b) ---
  bool foodStopSet = false;
  DateTime? foodUndoUntil;
  PlannedRoute? _routeBeforeFood;

  PlannedRoute? get route => trip?.route;
  RouteFollower? get follower => _follower;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    autoReroute = _prefs!.getBool('autoReroute') ?? false;
    savedTrips = await store.trips();
    notifyListeners();
  }

  Future<void> setAutoReroute(bool v) async {
    autoReroute = v;
    await _prefs?.setBool('autoReroute', v);
    notifyListeners();
  }

  static String _newId() {
    final r = math.Random.secure();
    return List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  /// Fetches Fastest, Fun and Simple routes to [dest] from the rider's
  /// position and opens them for preview.
  Future<bool> plan(Place dest, {GeoPoint? from}) async {
    final start = from ?? lastFix?.point;
    if (start == null) {
      planError = 'Waiting for GPS';
      notifyListeners();
      return false;
    }
    planning = true;
    planError = null;
    trip = null;
    notifyListeners();
    try {
      final routes = await routing.routes(
        from: start,
        to: dest.point,
        headingDeg: lastFix?.headingDeg,
        profile: profile(),
      );
      if (routes.isEmpty) {
        planError = 'No route found';
        return false;
      }
      trip = PlannedTrip(
        id: _newId(),
        destination: dest,
        routes: routes,
        selected: routes.containsKey(RouteStyle.fastest)
            ? RouteStyle.fastest
            : routes.keys.first,
        createdAt: _clock(),
      );
      await store.addRecent(dest);
      await store.saveTrip(trip!);
      savedTrips = await store.trips();
      unawaited(packs.prepare(trip!));
      return true;
    } on ProxyException catch (e) {
      planError = e.riderMessage;
      return false;
    } catch (e) {
      planError = 'Could not get a route';
      debugPrint('plan failed: $e');
      return false;
    } finally {
      planning = false;
      notifyListeners();
    }
  }

  /// Opens a saved trip (works offline).
  void open(PlannedTrip t) {
    trip = t;
    planError = null;
    notifyListeners();
  }

  Future<void> selectStyle(RouteStyle s) async {
    final t = trip;
    if (t == null || !t.routes.containsKey(s) || t.selected == s) return;
    t.selected = s;
    await store.saveTrip(t);
    // The pack follows the route the rider picked.
    await packs.delete(t.id);
    unawaited(packs.prepare(t));
    notifyListeners();
  }

  Future<void> removeTrip(String id) async {
    await store.removeTrip(id);
    await packs.delete(id);
    if (trip?.id == id) trip = null;
    savedTrips = await store.trips();
    notifyListeners();
  }

  void start() {
    final r = route;
    if (r == null) return;
    riding = true;
    arrived = false;
    askReroute = false;
    rerouteError = null;
    fuelStopSet = false;
    fuelUndoUntil = null;
    _routeBeforeFuel = null;
    foodStopSet = false;
    foodUndoUntil = null;
    _routeBeforeFood = null;
    _follower = RouteFollower(r);
    offRoute.reset();
    final f = lastFix;
    snapshot = f == null
        ? _follower!.snapshotFor(_follower!.snap(r.start))
        : _follower!.update(f.point);
    unawaited(packs.markRidden(trip!.id));
    notifyListeners();
  }

  void end() {
    riding = false;
    _follower = null;
    snapshot = null;
    askReroute = false;
    rerouteError = null;
    fuelStopSet = false;
    notifyListeners();
  }

  void onFix(Fix f) {
    lastFix = f;
    final fol = _follower;
    if (riding && fol != null) {
      snapshot = fol.update(f.point);
      if (snapshot!.arrived) arrived = true;
      final became = offRoute.addFix(
        offsetM: snapshot!.fix.offsetM,
        at: f.time,
        accuracyM: f.accuracyM,
      );
      if (!offRoute.offRoute) {
        if (askReroute) askReroute = false;
        rerouteError = null;
      }
      if (became && !arrived) {
        if (autoReroute) {
          unawaited(reroute());
        } else {
          askReroute = true;
          unawaited(speak?.call('Off route. New route?'));
        }
      }
    }
    if (fuelUndoUntil != null && f.time.isAfter(fuelUndoUntil!)) {
      fuelUndoUntil = null;
    }
    if (foodUndoUntil != null && f.time.isAfter(foodUndoUntil!)) {
      foodUndoUntil = null;
    }
    _maybeRefreshFuel(f);
    notifyListeners();
  }

  /// Distance and bearing from the rider back to the nearest point of the
  /// route, while off it.
  ({double distanceM, double bearing})? get backToRoute {
    final s = snapshot, f = lastFix;
    if (s == null || f == null || !offRoute.offRoute) return null;
    return (
      distanceM: s.fix.offsetM,
      bearing: bearingDeg(f.point, s.fix.snapped),
    );
  }

  /// "Yes, reroute": fetch a new route from here, at most once every 30 s.
  Future<void> reroute({List<GeoPoint>? via}) async {
    final t = trip, f = lastFix;
    if (t == null || f == null || rerouting) return;
    final now = f.time;
    if (!offRoute.canReroute(now) && via == null) return;
    rerouting = true;
    askReroute = false;
    rerouteError = null;
    notifyListeners();
    try {
      offRoute.markRerouted(now);
      final r = await routing.routes(
        from: f.point,
        to: t.destination.point,
        via: via ?? const [],
        headingDeg: f.headingDeg,
        profile: profile(),
        styles: [t.selected],
      );
      final nr = r[t.selected] ?? (r.isEmpty ? null : r.values.first);
      if (nr == null) throw const ProxyException(ProxyFailure.server, 'empty');
      _useRoute(nr);
    } on ProxyException catch (e) {
      rerouteError = e.kind == ProxyFailure.offline
          ? 'No signal for a new route. Head back to the line.'
          : e.riderMessage;
    } catch (e) {
      rerouteError = 'Could not get a new route';
    } finally {
      rerouting = false;
      notifyListeners();
    }
  }

  void _useRoute(PlannedRoute r) {
    final t = trip!;
    t.routes[t.selected] = r;
    _follower = RouteFollower(r);
    offRoute.reset();
    final f = lastFix;
    if (f != null) snapshot = _follower!.update(f.point);
    unawaited(store.saveTrip(t));
  }

  /// "Keep my way".
  void declineReroute() {
    askReroute = false;
    offRoute.dismiss();
    notifyListeners();
  }

  // --- fuel ---

  void _maybeRefreshFuel(Fix f) {
    final at = _fuelCheckedAt, near = _fuelCheckedNear;
    final due =
        at == null ||
        near == null ||
        f.time.difference(at) > const Duration(minutes: 2) ||
        distanceM(near, f.point) > 1500;
    if (!due || fuelStopSet) return;
    _fuelCheckedAt = f.time;
    _fuelCheckedNear = f.point;
    unawaited(refreshFuel());
  }

  /// Finds the pump the Fuel button offers: ahead on the route within a
  /// 500 m detour if riding a route, else the nearest one ahead.
  Future<void> refreshFuel() async {
    final f = lastFix;
    if (f == null) return;
    List<Place> pumps;
    try {
      pumps = await search.nearby(PlaceKind.fuel, f.point);
    } catch (_) {
      return; // offline: keep the last answer
    }
    fuel = pickPump(pumps, f, riding ? _follower : null, snapshot);
    notifyListeners();
  }

  /// Pure picking rule, also used by tests.
  static FuelPick? pickPump(
    List<Place> pumps,
    Fix at,
    RouteFollower? follower,
    NavSnapshot? snap,
  ) {
    FuelPick? best;
    for (final p in pumps) {
      if (follower != null && snap != null) {
        final s = follower.geometry.snap(p.point, hint: 0);
        final ahead = s.alongM - snap.fix.alongM;
        if (s.offsetM > 500 || ahead < 0) continue;
        // Detour there and back at about 25 km/h in town.
        final extra = s.offsetM < 60 ? 0.0 : 2 * s.offsetM / 7;
        if (best == null || ahead < best.distanceM) {
          best = FuelPick(
            place: p,
            distanceM: ahead,
            onRoute: s.offsetM < 60,
            extraS: extra,
          );
        }
      } else {
        final d = distanceM(at.point, p.point);
        final b = bearingDeg(at.point, p.point);
        var diff = (b - at.headingDeg).abs() % 360;
        if (diff > 180) diff = 360 - diff;
        final ahead = at.speedMs < 2 || diff <= 90;
        if (!ahead) continue;
        if (best == null || d < best.distanceM) {
          best = FuelPick(place: p, distanceM: d, onRoute: false, extraS: 0);
        }
      }
    }
    return best;
  }

  /// One tap on Fuel: add the pump as a stop. Tap again within 6 s to undo.
  Future<void> toggleFuelStop() async {
    final now = lastFix?.time ?? _clock();
    if (fuelStopSet) {
      if (fuelUndoUntil != null && now.isBefore(fuelUndoUntil!)) {
        final prev = _routeBeforeFuel;
        if (prev != null) _useRoute(prev);
      }
      fuelStopSet = false;
      fuelUndoUntil = null;
      notifyListeners();
      return;
    }
    final pick = fuel;
    if (pick == null || !riding) return;
    _routeBeforeFuel = route;
    fuelStopSet = true;
    fuelUndoUntil = now.add(fuelUndoWindow);
    notifyListeners();
    await reroute(via: [pick.place.point]);
    if (rerouteError != null) {
      fuelStopSet = false;
      fuelUndoUntil = null;
      notifyListeners();
    }
  }

  /// One tap on Food + WC: add the stop as a via point. Tap again within
  /// 6 s to undo; after that a tap just clears the mark.
  Future<void> toggleFoodStop(GeoPoint? stop) async {
    final now = lastFix?.time ?? _clock();
    if (foodStopSet) {
      if (foodUndoUntil != null && now.isBefore(foodUndoUntil!)) {
        final prev = _routeBeforeFood;
        if (prev != null) _useRoute(prev);
      }
      foodStopSet = false;
      foodUndoUntil = null;
      notifyListeners();
      return;
    }
    if (stop == null || !riding) return;
    _routeBeforeFood = route;
    foodStopSet = true;
    foodUndoUntil = now.add(fuelUndoWindow);
    notifyListeners();
    await reroute(via: [stop]);
    if (rerouteError != null) {
      foodStopSet = false;
      foodUndoUntil = null;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _fixSub.cancel();
    super.dispose();
  }
}

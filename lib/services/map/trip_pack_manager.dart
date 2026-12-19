import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/geo.dart';
import '../../core/nav/corridor.dart';
import '../../core/nav/route_progress.dart';
import '../../core/safety/places.dart';
import 'place_store.dart';
import 'provider_config.dart';
import 'trip_pack.dart';

/// Downloads and keeps offline trip packs (SDD: Offline trip pack).
///
/// - Planned trips get a pack right away; a one-part pack starts on its own
///   on Wi-Fi, otherwise the rider taps once on mobile data after seeing the
///   size.
/// - OpenFreeMap asks that each download of a long route is started by the
///   rider, so a pack of several parts downloads one part per tap.
/// - A part that fails because the connection dropped resumes when the
///   connection comes back.
class TripPackManager extends ChangeNotifier {
  TripPackManager({
    required this.store,
    required this.engine,
    required this.network,
    this.config = MapProviderConfig.defaults,
    this.freeBytes,
    this.maxTilesPerPart = 2800,
    this.corridor,
  });

  /// Places along a route (the proxy's `/corridor`), for M2b.
  final Future<List<CorridorPlace>> Function(List<GeoPoint> shape)? corridor;

  /// Tile limit per part (OpenFreeMap allows 3,000 per download).
  final int maxTilesPerPart;

  final PlaceStore store;
  final OfflineMapEngine engine;
  final NetworkInfo network;
  final MapProviderConfig config;

  /// Free space on the phone, if the platform can tell.
  final Future<int?> Function()? freeBytes;

  /// Warn before a download that would leave less than this free.
  static const minFreeAfterBytes = 500 * 1024 * 1024;

  final Map<String, TripPack> _packs = {};
  final Set<String> _wantResume = {};
  final Set<String> _wantPlaces = {};
  final Map<String, List<GeoPoint>> _routes = {};
  StreamSubscription<bool>? _netSub;
  bool _busy = false;
  final List<(String, int)> _queue = [];

  List<TripPack> get packs => _packs.values.toList();
  TripPack? pack(String id) => _packs[id];

  Future<void> load() async {
    for (final p in await store.packs()) {
      _packs[p.id] = p;
    }
    _netSub = network.onlineChanges.listen((online) {
      if (!online) return;
      for (final id in _wantPlaces.toList()) {
        final route = _routes[id];
        if (route != null) fetchPlaces(id, route);
      }
      for (final id in _wantResume.toList()) {
        final part = _packs[id]?.nextPart;
        if (part != null) download(id, part.index);
      }
    });
    notifyListeners();
  }

  /// Plans the pack for a trip's chosen route (and the alternatives when
  /// [withAlternatives]) and starts it if the policy allows.
  Future<TripPack> prepare(
    PlannedTrip trip, {
    bool withAlternatives = false,
  }) async {
    final existing = _packs[trip.id];
    final line = [
      ...trip.route.shape,
      if (withAlternatives)
        for (final r in trip.routes.values)
          if (r != trip.route) ...r.shape,
    ];
    _routes[trip.id] = trip.route.shape;
    if (existing != null && !withAlternatives) {
      if (!existing.placesSaved)
        unawaited(fetchPlaces(trip.id, trip.route.shape));
      return existing;
    }
    if (existing != null) await delete(existing.id);
    final plan = planCorridor(line, maxTilesPerPart: maxTilesPerPart);
    final pack = TripPack.fromPlan(trip.id, trip.destination.name, plan);
    _packs[pack.id] = pack;
    await store.savePack(pack);
    notifyListeners();
    unawaited(fetchPlaces(pack.id, trip.route.shape));
    if (pack.parts.length == 1 && await network.isWifi()) {
      unawaited(download(pack.id, 0));
    }
    return pack;
  }

  /// Saves the places along the route into the pack. Small (a few KB), so
  /// it runs on any connection; retried when the connection comes back.
  Future<void> fetchPlaces(String packId, List<GeoPoint> shape) async {
    final c = corridor;
    final pack = _packs[packId];
    if (c == null || pack == null || pack.placesSaved) return;
    _routes[packId] = shape;
    _wantPlaces.add(packId);
    try {
      final raw = await c(shape);
      pack
        ..places = placeAlong(raw, RouteGeometry(shape))
        ..placesSaved = true;
      _wantPlaces.remove(packId);
      await store.savePack(pack);
      notifyListeners();
    } catch (e) {
      debugPrint('Trip pack places failed: $e');
    }
  }

  /// Whether downloading [pack]'s next part would leave under 500 MB free.
  Future<bool> lowStorageFor(TripPack pack) async {
    final free = await freeBytes?.call();
    final part = pack.nextPart;
    if (free == null || part == null) return false;
    return free - part.estimatedBytes < minFreeAfterBytes;
  }

  /// Downloads one part. Parts queue up; one runs at a time.
  Future<void> download(String packId, int partIndex) async {
    final pack = _packs[packId];
    if (pack == null) return;
    final part = pack.parts[partIndex];
    if (part.status == PackPartStatus.done ||
        part.status == PackPartStatus.downloading) {
      return;
    }
    _wantResume.add(packId);
    if (_busy) {
      if (!_queue.contains((packId, partIndex))) {
        _queue.add((packId, partIndex));
      }
      part.status = PackPartStatus.pending;
      notifyListeners();
      return;
    }
    _busy = true;
    part.status = PackPartStatus.downloading;
    part.progress = 0;
    notifyListeners();
    try {
      final styles = [config.dayStyleUrl, config.nightStyleUrl];
      final jobs = part.regions.length * styles.length;
      var doneJobs = 0;
      var bytesBefore = 0;
      for (var r = 0; r < part.regions.length; r++) {
        final region = part.regions[r];
        for (var s = 0; s < styles.length; s++) {
          if (region.regionIds.length > s) {
            doneJobs++;
            continue; // already downloaded before a dropped connection
          }
          final id = await engine.download(
            bounds: region.bounds,
            styleUrl: styles[s],
            minZoom: 5,
            maxZoom: 15,
            metadata: {
              'pack': pack.id,
              'part': partIndex,
              'region': r,
              'style': s == 0 ? 'day' : 'night',
            },
            onProgress: (p, bytes) {
              part.progress = (doneJobs + p) / jobs;
              part.bytesDone = bytesBefore + bytes;
              notifyListeners();
            },
          );
          region.regionIds.add(id);
          doneJobs++;
          bytesBefore = part.bytesDone;
          await store.savePack(pack);
        }
      }
      part.status = PackPartStatus.done;
      part.progress = 1;
      if (pack.isDone) _wantResume.remove(packId);
    } catch (e) {
      debugPrint('Trip pack part $partIndex failed: $e');
      part.status = PackPartStatus.failed;
    } finally {
      await store.savePack(pack);
      _busy = false;
      notifyListeners();
    }
    if (_queue.isNotEmpty) {
      final (id, idx) = _queue.removeAt(0);
      await download(id, idx);
    }
  }

  /// Downloads the next part the rider hasn't got yet (one tap = one part).
  Future<void> downloadNext(String packId) async {
    final part = _packs[packId]?.nextPart;
    if (part != null) await download(packId, part.index);
  }

  Future<void> markRidden(String packId) async {
    final p = _packs[packId];
    if (p == null) return;
    p.lastRideAt = DateTime.now();
    await store.savePack(p);
  }

  Future<void> delete(String packId) async {
    final p = _packs.remove(packId);
    _wantResume.remove(packId);
    _wantPlaces.remove(packId);
    if (p == null) return;
    for (final part in p.parts) {
      for (final r in part.regions) {
        for (final id in r.regionIds) {
          try {
            await engine.delete(id);
          } catch (_) {}
        }
      }
    }
    await store.removePack(packId);
    notifyListeners();
  }

  /// Auto-clean: packs ridden more than [after] ago are deleted.
  Future<int> autoClean({
    Duration after = const Duration(days: 30),
    DateTime? now,
  }) async {
    final t = now ?? DateTime.now();
    var n = 0;
    for (final p in packs) {
      final last = p.lastRideAt;
      if (last != null && t.difference(last) > after) {
        await delete(p.id);
        n++;
      }
    }
    return n;
  }

  bool _disposed = false;

  /// Downloads and place lookups finish after the screen that started them
  /// may be gone; they must not notify a disposed manager.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _netSub?.cancel();
    super.dispose();
  }
}

String formatBytes(int b) {
  if (b < 1024 * 1024) return '${(b / 1024).ceil()} KB';
  final mb = b / (1024 * 1024);
  return mb < 10 ? '${mb.toStringAsFixed(1)} MB' : '${mb.round()} MB';
}

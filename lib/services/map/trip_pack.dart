import 'dart:async';

import '../../core/geo.dart';
import '../../core/nav/corridor.dart';
import '../../core/safety/places.dart';

enum PackPartStatus { pending, downloading, done, failed }

class PackRegion {
  PackRegion(this.bounds, this.tiles, [List<int>? regionIds])
    : regionIds = regionIds ?? [];
  final GeoBounds bounds;
  final int tiles;

  /// MapLibre's ids for the downloaded regions (one per map style).
  final List<int> regionIds;

  Map<String, dynamic> toJson() => {
    'bounds': bounds.toJson(),
    'tiles': tiles,
    'regionIds': regionIds,
  };
  factory PackRegion.fromJson(Map<String, dynamic> j) => PackRegion(
    GeoBounds.fromJson((j['bounds'] as Map).cast<String, dynamic>()),
    (j['tiles'] as num).toInt(),
    [for (final i in (j['regionIds'] as List? ?? const [])) (i as num).toInt()],
  );
}

class PackPart {
  PackPart({
    required this.index,
    required this.regions,
    required this.tiles,
    required this.estimatedBytes,
    this.status = PackPartStatus.pending,
    this.bytesDone = 0,
  });

  final int index;
  final List<PackRegion> regions;
  final int tiles, estimatedBytes;
  PackPartStatus status;
  int bytesDone;
  double progress = 0;

  Map<String, dynamic> toJson() => {
    'index': index,
    'regions': [for (final r in regions) r.toJson()],
    'tiles': tiles,
    'estimatedBytes': estimatedBytes,
    // A download cut short by the app closing resumes as pending.
    'status': status == PackPartStatus.downloading
        ? PackPartStatus.pending.name
        : status.name,
    'bytesDone': bytesDone,
  };
  factory PackPart.fromJson(Map<String, dynamic> j) => PackPart(
    index: (j['index'] as num).toInt(),
    regions: [
      for (final r in j['regions'] as List)
        PackRegion.fromJson((r as Map).cast<String, dynamic>()),
    ],
    tiles: (j['tiles'] as num).toInt(),
    estimatedBytes: (j['estimatedBytes'] as num).toInt(),
    status: PackPartStatus.values.byName(j['status'] as String),
    bytesDone: (j['bytesDone'] as num?)?.toInt() ?? 0,
  );
}

enum PackStatus { notStarted, downloading, partial, done, failed }

/// The offline map for one planned trip.
class TripPack {
  TripPack({
    required this.id,
    required this.name,
    required this.parts,
    required this.createdAt,
    this.lastRideAt,
    List<CorridorPlace>? places,
    this.placesSaved = false,
  }) : places = places ?? [];

  final String id, name;
  final List<PackPart> parts;

  /// Pumps, rest stops, hospitals, police and mechanics along the route,
  /// placed along it (M2b). Saved once, used offline.
  List<CorridorPlace> places;
  bool placesSaved;
  final DateTime createdAt;
  DateTime? lastRideAt;

  int get estimatedBytes => parts.fold(0, (a, p) => a + p.estimatedBytes);
  int get bytesDone => parts.fold(0, (a, p) => a + p.bytesDone);
  int get tiles => parts.fold(0, (a, p) => a + p.tiles);
  bool get isDone => parts.every((p) => p.status == PackPartStatus.done);
  int get partsDone =>
      parts.where((p) => p.status == PackPartStatus.done).length;

  /// The first part still to download, if any.
  PackPart? get nextPart {
    for (final p in parts) {
      if (p.status != PackPartStatus.done) return p;
    }
    return null;
  }

  PackStatus get status {
    if (isDone) return PackStatus.done;
    if (parts.any((p) => p.status == PackPartStatus.downloading)) {
      return PackStatus.downloading;
    }
    if (parts.any((p) => p.status == PackPartStatus.failed)) {
      return PackStatus.failed;
    }
    return partsDone > 0 ? PackStatus.partial : PackStatus.notStarted;
  }

  /// 0..1 over the whole pack, weighted by tiles.
  double get progress {
    if (tiles == 0) return isDone ? 1 : 0;
    var done = 0.0;
    for (final p in parts) {
      done += p.tiles * (p.status == PackPartStatus.done ? 1.0 : p.progress);
    }
    return (done / tiles).clamp(0.0, 1.0);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'parts': [for (final p in parts) p.toJson()],
    'createdAt': createdAt.toIso8601String(),
    if (lastRideAt != null) 'lastRideAt': lastRideAt!.toIso8601String(),
    if (placesSaved) 'placesSaved': true,
    if (places.isNotEmpty) 'places': [for (final p in places) p.toJson()],
  };

  factory TripPack.fromJson(Map<String, dynamic> j) => TripPack(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    parts: [
      for (final p in j['parts'] as List)
        PackPart.fromJson((p as Map).cast<String, dynamic>()),
    ],
    createdAt: DateTime.parse(j['createdAt'] as String),
    lastRideAt: j['lastRideAt'] == null
        ? null
        : DateTime.parse(j['lastRideAt'] as String),
    placesSaved: j['placesSaved'] as bool? ?? false,
    places: [
      for (final p in (j['places'] as List?) ?? const [])
        ?CorridorPlace.fromJson((p as Map).cast<String, dynamic>()),
    ],
  );

  factory TripPack.fromPlan(String id, String name, TripPackPlan plan) =>
      TripPack(
        id: id,
        name: name,
        createdAt: DateTime.now(),
        parts: [
          for (final p in plan.parts)
            PackPart(
              index: p.index,
              tiles: p.tiles,
              estimatedBytes: p.estimatedBytes,
              regions: [
                for (final r in p.regions) PackRegion(r.bounds, r.tileCount),
              ],
            ),
        ],
      );
}

/// What the app needs from the map engine's offline store.
abstract class OfflineMapEngine {
  /// Downloads one box; resolves with the engine's region id when complete.
  /// [onProgress] gets 0..1 and bytes so far.
  Future<int> download({
    required GeoBounds bounds,
    required String styleUrl,
    required double minZoom,
    required double maxZoom,
    required Map<String, dynamic> metadata,
    required void Function(double progress, int bytes) onProgress,
  });

  Future<void> delete(int regionId);
}

/// Is there a connection, and is it Wi-Fi?
abstract class NetworkInfo {
  Future<bool> isOnline();
  Future<bool> isWifi();
  Stream<bool> get onlineChanges;
}

/// A network that is always up, for tests.
class FixedNetwork implements NetworkInfo {
  FixedNetwork({this.online = true, this.wifi = true});
  bool online, wifi;
  final _ctl = StreamController<bool>.broadcast();
  void set(bool v) {
    online = v;
    _ctl.add(v);
  }

  @override
  Future<bool> isOnline() async => online;
  @override
  Future<bool> isWifi() async => online && wifi;
  @override
  Stream<bool> get onlineChanges => _ctl.stream;
}

import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../core/nav/route.dart';
import 'trip_pack.dart';

/// A planned ride saved on the phone: destination, every style's route and
/// which one the rider picked. Riding it needs no network.
class PlannedTrip {
  PlannedTrip({
    required this.id,
    required this.destination,
    required this.routes,
    required this.selected,
    required this.createdAt,
  });

  final String id;
  final Place destination;
  final Map<RouteStyle, PlannedRoute> routes;
  RouteStyle selected;
  final DateTime createdAt;

  PlannedRoute get route => routes[selected] ?? routes.values.first;

  Map<String, dynamic> toJson() => {
    'id': id,
    'destination': destination.toJson(),
    'routes': {for (final e in routes.entries) e.key.name: e.value.toJson()},
    'selected': selected.name,
    'createdAt': createdAt.toIso8601String(),
  };

  factory PlannedTrip.fromJson(Map<String, dynamic> j) => PlannedTrip(
    id: j['id'] as String,
    destination: Place.fromJson(
      (j['destination'] as Map).cast<String, dynamic>(),
    ),
    routes: {
      for (final e in (j['routes'] as Map).cast<String, dynamic>().entries)
        RouteStyle.values.byName(e.key): PlannedRoute.fromJson(
          (e.value as Map).cast<String, dynamic>(),
        ),
    },
    selected: RouteStyle.values.byName(j['selected'] as String),
    createdAt: DateTime.parse(j['createdAt'] as String),
  );
}

/// Saved places (Home, Work, favourites), recent searches, planned trips and
/// trip packs. All of it works offline.
abstract class PlaceStore {
  Future<Map<String, Place>> savedPlaces();
  Future<void> savePlace(String label, Place place);
  Future<void> removePlace(String label);

  Future<List<Place>> recents({int limit = 8});
  Future<void> addRecent(Place place);

  Future<List<PlannedTrip>> trips();
  Future<void> saveTrip(PlannedTrip trip);
  Future<void> removeTrip(String id);

  Future<List<TripPack>> packs();
  Future<void> savePack(TripPack pack);
  Future<void> removePack(String id);
}

/// Keeps everything in memory. Used in tests and as a fallback when the
/// database can't open.
class MemoryPlaceStore implements PlaceStore {
  final Map<String, Place> _saved = {};
  final List<Place> _recents = [];
  final Map<String, String> _trips = {};
  final Map<String, String> _packs = {};

  @override
  Future<Map<String, Place>> savedPlaces() async => Map.of(_saved);
  @override
  Future<void> savePlace(String label, Place place) async =>
      _saved[label] = place;
  @override
  Future<void> removePlace(String label) async => _saved.remove(label);

  @override
  Future<List<Place>> recents({int limit = 8}) async =>
      _recents.take(limit).toList();
  @override
  Future<void> addRecent(Place place) async {
    _recents.removeWhere((r) => _sameSpot(r, place));
    _recents.insert(0, place);
    if (_recents.length > 30) _recents.removeLast();
  }

  // Stored encoded, like the database, so tests cover serialisation too.
  @override
  Future<List<PlannedTrip>> trips() async => [
    for (final t in _trips.values.toList().reversed)
      PlannedTrip.fromJson(jsonDecode(t) as Map<String, dynamic>),
  ];
  @override
  Future<void> saveTrip(PlannedTrip trip) async {
    _trips.remove(trip.id);
    _trips[trip.id] = jsonEncode(trip.toJson());
  }

  @override
  Future<void> removeTrip(String id) async => _trips.remove(id);

  @override
  Future<List<TripPack>> packs() async => [
    for (final s in _packs.values)
      TripPack.fromJson(jsonDecode(s) as Map<String, dynamic>),
  ];
  @override
  Future<void> savePack(TripPack pack) async =>
      _packs[pack.id] = jsonEncode(pack.toJson());
  @override
  Future<void> removePack(String id) async => _packs.remove(id);
}

bool _sameSpot(Place a, Place b) =>
    (a.point.lat - b.point.lat).abs() < 1e-4 &&
    (a.point.lng - b.point.lng).abs() < 1e-4;

/// SQLite on the phone.
class SqlitePlaceStore implements PlaceStore {
  SqlitePlaceStore._(this._db);
  final Database _db;

  static Future<SqlitePlaceStore> open() async {
    final db = await openDatabase(
      p.join(await getDatabasesPath(), 'ridedeck.db'),
      version: 1,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE places (label TEXT PRIMARY KEY, json TEXT NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE recents (id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'json TEXT NOT NULL, lat REAL, lng REAL, used INTEGER NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE trips (id TEXT PRIMARY KEY, json TEXT NOT NULL, '
          'created INTEGER NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE packs (id TEXT PRIMARY KEY, json TEXT NOT NULL)',
        );
      },
    );
    return SqlitePlaceStore._(db);
  }

  Map<String, dynamic> _j(Object? s) =>
      jsonDecode(s as String) as Map<String, dynamic>;

  @override
  Future<Map<String, Place>> savedPlaces() async {
    final rows = await _db.query('places');
    return {
      for (final r in rows) r['label'] as String: Place.fromJson(_j(r['json'])),
    };
  }

  @override
  Future<void> savePlace(String label, Place place) => _db.insert('places', {
    'label': label,
    'json': jsonEncode(place.toJson()),
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<void> removePlace(String label) =>
      _db.delete('places', where: 'label = ?', whereArgs: [label]);

  @override
  Future<List<Place>> recents({int limit = 8}) async {
    final rows = await _db.query('recents', orderBy: 'used DESC', limit: limit);
    return [for (final r in rows) Place.fromJson(_j(r['json']))];
  }

  @override
  Future<void> addRecent(Place place) async {
    await _db.delete(
      'recents',
      where: 'abs(lat - ?) < 0.0001 AND abs(lng - ?) < 0.0001',
      whereArgs: [place.point.lat, place.point.lng],
    );
    await _db.insert('recents', {
      'json': jsonEncode(place.toJson()),
      'lat': place.point.lat,
      'lng': place.point.lng,
      'used': DateTime.now().millisecondsSinceEpoch,
    });
    await _db.execute(
      'DELETE FROM recents WHERE id NOT IN '
      '(SELECT id FROM recents ORDER BY used DESC LIMIT 30)',
    );
  }

  @override
  Future<List<PlannedTrip>> trips() async {
    final rows = await _db.query('trips', orderBy: 'created DESC');
    return [for (final r in rows) PlannedTrip.fromJson(_j(r['json']))];
  }

  @override
  Future<void> saveTrip(PlannedTrip trip) => _db.insert('trips', {
    'id': trip.id,
    'json': jsonEncode(trip.toJson()),
    'created': trip.createdAt.millisecondsSinceEpoch,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<void> removeTrip(String id) =>
      _db.delete('trips', where: 'id = ?', whereArgs: [id]);

  @override
  Future<List<TripPack>> packs() async {
    final rows = await _db.query('packs');
    return [for (final r in rows) TripPack.fromJson(_j(r['json']))];
  }

  @override
  Future<void> savePack(TripPack pack) => _db.insert('packs', {
    'id': pack.id,
    'json': jsonEncode(pack.toJson()),
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<void> removePack(String id) =>
      _db.delete('packs', where: 'id = ?', whereArgs: [id]);
}

import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../core/geo.dart';
import '../../core/ride/ride_analyzer.dart';
import '../../core/ride/track.dart';

enum RideStatus { recording, paused, done }

/// One ride in the history. Belongs to its start date, however long it ran.
class RideRecord {
  RideRecord({
    required this.id,
    required this.start,
    this.end,
    this.status = RideStatus.recording,
    this.destinationName,
    this.destination,
    RideStats? stats,
    List<RideStop>? stops,
    this.pointCount = 0,
    this.pointsDropped = false,
    this.mockLocation = false,
  }) : stats = stats ?? RideStats(),
       stops = stops ?? [];

  final String id;
  final DateTime start;
  DateTime? end;
  RideStatus status;
  final String? destinationName;
  final GeoPoint? destination;
  RideStats stats;
  List<RideStop> stops;
  int pointCount;

  /// Storage ran low, so later track points weren't kept (stats still were).
  bool pointsDropped;

  /// Some fixes came from a mock-location app.
  bool mockLocation;

  String get title => destinationName == null || destinationName!.isEmpty
      ? 'Ride'
      : 'To $destinationName';

  Map<String, dynamic> toJson() => {
    'id': id,
    'start': start.toIso8601String(),
    if (end != null) 'end': end!.toIso8601String(),
    'status': status.name,
    if (destinationName != null) 'destinationName': destinationName,
    if (destination != null) 'destination': destination!.toJson(),
    'stats': stats.toJson(),
    'stops': [for (final s in stops) s.toJson()],
    'pointCount': pointCount,
    if (pointsDropped) 'pointsDropped': true,
    if (mockLocation) 'mockLocation': true,
  };

  factory RideRecord.fromJson(Map<String, dynamic> j) => RideRecord(
    id: j['id'] as String,
    start: DateTime.parse(j['start'] as String),
    end: j['end'] == null ? null : DateTime.parse(j['end'] as String),
    status: RideStatus.values.asNameMap()[j['status']] ?? RideStatus.done,
    destinationName: j['destinationName'] as String?,
    destination: j['destination'] == null
        ? null
        : GeoPoint.fromJson((j['destination'] as Map).cast<String, dynamic>()),
    stats: RideStats.fromJson(
      (j['stats'] as Map? ?? const {}).cast<String, dynamic>(),
    ),
    stops: [
      for (final s in (j['stops'] as List?) ?? const [])
        RideStop.fromJson((s as Map).cast<String, dynamic>()),
    ],
    pointCount: (j['pointCount'] as num?)?.toInt() ?? 0,
    pointsDropped: j['pointsDropped'] as bool? ?? false,
    mockLocation: j['mockLocation'] as bool? ?? false,
  );
}

/// Rides with their tracks, plus small records kept as JSON by key (bike,
/// fuel log, reminders, parking spot, and the safety kit's contacts and
/// medical ID). Everything stays on the phone.
abstract class RideStore {
  Future<void> saveRide(RideRecord r);
  Future<RideRecord?> ride(String id);

  /// Newest first.
  Future<List<RideRecord>> rides({int? limit, int offset = 0});
  Future<void> deleteRide(String id);

  /// A ride left recording or paused when the app was killed.
  Future<RideRecord?> unfinished();

  Future<void> addPoints(String rideId, List<TrackPoint> points);
  Future<List<TrackPoint>> points(String rideId);

  Future<Object?> getJson(String key);
  Future<void> putJson(String key, Object? value);
}

Map<String, dynamic> _pointJson(TrackPoint p) => {
  't': p.time.millisecondsSinceEpoch,
  'lat': p.point.lat,
  'lng': p.point.lng,
  's': p.speedMs,
  'a': p.accuracyM,
  if (p.altitudeM != null) 'h': p.altitudeM,
  if (p.gapBefore) 'g': 1,
};

TrackPoint _pointFrom(Map<String, Object?> r) => TrackPoint(
  time: DateTime.fromMillisecondsSinceEpoch((r['t'] as num).toInt()),
  point: GeoPoint((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble()),
  speedMs: (r['s'] as num?)?.toDouble() ?? 0,
  accuracyM: (r['a'] as num?)?.toDouble() ?? 0,
  altitudeM: (r['h'] as num?)?.toDouble(),
  gapBefore: (r['g'] as num?) == 1,
);

class MemoryRideStore implements RideStore {
  final Map<String, String> _rides = {};
  final Map<String, List<Map<String, dynamic>>> _points = {};
  final Map<String, String> _kv = {};

  @override
  Future<void> saveRide(RideRecord r) async =>
      _rides[r.id] = jsonEncode(r.toJson());

  @override
  Future<RideRecord?> ride(String id) async {
    final s = _rides[id];
    return s == null
        ? null
        : RideRecord.fromJson(jsonDecode(s) as Map<String, dynamic>);
  }

  @override
  Future<List<RideRecord>> rides({int? limit, int offset = 0}) async {
    final all = [
      for (final s in _rides.values)
        RideRecord.fromJson(jsonDecode(s) as Map<String, dynamic>),
    ]..sort((a, b) => b.start.compareTo(a.start));
    final rest = all.skip(offset);
    return (limit == null ? rest : rest.take(limit)).toList();
  }

  @override
  Future<void> deleteRide(String id) async {
    _rides.remove(id);
    _points.remove(id);
  }

  @override
  Future<RideRecord?> unfinished() async {
    for (final r in await rides()) {
      if (r.status != RideStatus.done) return r;
    }
    return null;
  }

  @override
  Future<void> addPoints(String rideId, List<TrackPoint> points) async =>
      (_points[rideId] ??= []).addAll(points.map(_pointJson));

  @override
  Future<List<TrackPoint>> points(String rideId) async => [
    for (final j in _points[rideId] ?? const <Map<String, dynamic>>[])
      _pointFrom(j),
  ];

  @override
  Future<Object?> getJson(String key) async {
    final s = _kv[key];
    return s == null ? null : jsonDecode(s);
  }

  @override
  Future<void> putJson(String key, Object? value) async {
    if (value == null) {
      _kv.remove(key);
    } else {
      _kv[key] = jsonEncode(value);
    }
  }
}

/// SQLite on the phone, in its own file so it never needs the places
/// database to migrate.
class SqliteRideStore implements RideStore {
  SqliteRideStore._(this._db);
  final Database _db;

  static Future<SqliteRideStore> open({String name = 'rides.db'}) async {
    final db = await openDatabase(
      p.join(await getDatabasesPath(), name),
      version: 1,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE rides (id TEXT PRIMARY KEY, start INTEGER NOT NULL, '
          'status TEXT NOT NULL, json TEXT NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE points (ride TEXT NOT NULL, t INTEGER NOT NULL, '
          'lat REAL NOT NULL, lng REAL NOT NULL, s REAL, a REAL, h REAL, '
          'g INTEGER)',
        );
        await db.execute('CREATE INDEX points_ride ON points (ride, t)');
        await db.execute(
          'CREATE TABLE kv (key TEXT PRIMARY KEY, json TEXT NOT NULL)',
        );
      },
    );
    return SqliteRideStore._(db);
  }

  RideRecord _r(Map<String, Object?> row) => RideRecord.fromJson(
    jsonDecode(row['json'] as String) as Map<String, dynamic>,
  );

  @override
  Future<void> saveRide(RideRecord r) => _db.insert('rides', {
    'id': r.id,
    'start': r.start.millisecondsSinceEpoch,
    'status': r.status.name,
    'json': jsonEncode(r.toJson()),
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<RideRecord?> ride(String id) async {
    final rows = await _db.query('rides', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _r(rows.first);
  }

  @override
  Future<List<RideRecord>> rides({int? limit, int offset = 0}) async {
    final rows = await _db.query(
      'rides',
      orderBy: 'start DESC',
      limit: limit,
      offset: limit == null ? null : offset,
    );
    return [for (final r in rows) _r(r)];
  }

  @override
  Future<void> deleteRide(String id) async {
    await _db.delete('points', where: 'ride = ?', whereArgs: [id]);
    await _db.delete('rides', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<RideRecord?> unfinished() async {
    final rows = await _db.query(
      'rides',
      where: 'status != ?',
      whereArgs: [RideStatus.done.name],
      orderBy: 'start DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : _r(rows.first);
  }

  @override
  Future<void> addPoints(String rideId, List<TrackPoint> points) async {
    final b = _db.batch();
    for (final pt in points) {
      b.insert('points', {'ride': rideId, ..._pointJson(pt)});
    }
    await b.commit(noResult: true);
  }

  @override
  Future<List<TrackPoint>> points(String rideId) async {
    final rows = await _db.query(
      'points',
      where: 'ride = ?',
      whereArgs: [rideId],
      orderBy: 't',
    );
    return [for (final r in rows) _pointFrom(r)];
  }

  @override
  Future<Object?> getJson(String key) async {
    final rows = await _db.query('kv', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : jsonDecode(rows.first['json'] as String);
  }

  @override
  Future<void> putJson(String key, Object? value) async {
    if (value == null) {
      await _db.delete('kv', where: 'key = ?', whereArgs: [key]);
      return;
    }
    await _db.insert('kv', {
      'key': key,
      'json': jsonEncode(value),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

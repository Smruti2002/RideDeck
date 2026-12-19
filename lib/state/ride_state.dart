import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/fix.dart';
import '../core/geo.dart';
import '../core/ids.dart';
import '../core/ride/ride_analyzer.dart';
import '../core/ride/track.dart';
import '../services/ride/ride_store.dart';

/// Records rides (SDD, Ride capture): start, pause, resume, end, stats and
/// stops while riding, track points saved in batches, and "Tap to resume
/// your ride" after the app was killed.
class RideController extends ChangeNotifier {
  RideController({
    required this.store,
    required Stream<Fix> fixes,
    this.reverse,
    this.freeBytes,
    this.onRecordingChanged,
    this.onRideEnded,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _sub = fixes.listen(onFix);
  }

  final RideStore store;

  /// Place name for a stop, when online.
  final Future<String?> Function(GeoPoint p)? reverse;

  /// Free space on the phone, when the platform can tell.
  final Future<int?> Function()? freeBytes;

  /// The foreground service follows this.
  final void Function(bool recording)? onRecordingChanged;

  /// After a ride is saved: odometer, parking spot.
  final void Function(RideRecord ride, GeoPoint? lastPoint)? onRideEnded;

  final DateTime Function() _clock;
  late final StreamSubscription<Fix> _sub;

  RideRecord? current;
  RideAnalyzer? _an;
  final List<TrackPoint> _buffer = [];
  DateTime? _lastFlush, _lastSave, _lastSpaceCheck;
  Fix? lastFix;

  /// A ride left open when the app was killed or the phone restarted.
  RideRecord? resumable;

  /// The ride just ended, for its summary.
  RideRecord? finished;

  /// Under 500 MB free: shown as a warning.
  bool lowStorage = false;

  /// Points flushed to the database so far, for tests.
  int storedPoints = 0;

  bool get active => current != null;
  bool get recording => current?.status == RideStatus.recording;
  bool get paused => current?.status == RideStatus.paused;
  RideStats? get stats => current?.stats;
  RideStop? get currentStop => _an?.currentStop;
  RideAnalyzer? get analyzer => _an;

  static const _flushEvery = Duration(seconds: 15);
  static const _saveEvery = Duration(seconds: 30);
  static const lowSpaceBytes = 500 * 1024 * 1024;
  static const noPointsBytes = 100 * 1024 * 1024;

  Future<void> load() async {
    resumable = await store.unfinished();
    notifyListeners();
  }

  Future<void> start({String? destinationName, GeoPoint? destination}) async {
    if (current != null) return;
    final now = lastFix?.time ?? _clock();
    current = RideRecord(
      id: newId(),
      start: now,
      destinationName: destinationName,
      destination: destination,
    );
    _an = _newAnalyzer();
    finished = null;
    await store.saveRide(current!);
    _lastFlush = _lastSave = now;
    unawaited(_checkSpace(force: true));
    onRecordingChanged?.call(true);
    notifyListeners();
  }

  RideAnalyzer _newAnalyzer() {
    final a = RideAnalyzer();
    a.onStop = (s) => unawaited(_nameStop(s));
    return a;
  }

  Future<void> _nameStop(RideStop s) async {
    try {
      s.placeName = await reverse?.call(s.point);
    } catch (_) {
      // Offline: the stop stays unnamed.
    }
  }

  Future<void> pause() async {
    final r = current;
    if (r == null || r.status != RideStatus.recording) return;
    r.status = RideStatus.paused;
    _an!.breakSegment();
    await _flush();
    await store.saveRide(r);
    onRecordingChanged?.call(false);
    notifyListeners();
  }

  Future<void> resume() async {
    final r = current;
    if (r == null || r.status != RideStatus.paused) return;
    r.status = RideStatus.recording;
    await store.saveRide(r);
    onRecordingChanged?.call(true);
    notifyListeners();
  }

  /// Picks up a ride left open: its stats are rebuilt from the saved track
  /// and the next fix starts a new segment.
  Future<void> resumeUnfinished() async {
    final r = resumable;
    if (r == null || current != null) return;
    resumable = null;
    final pts = await store.points(r.id);
    final a = RideAnalyzer.replay(pts);
    a.onStop = (s) => unawaited(_nameStop(s));
    a.breakSegment();
    r.stats = a.stats;
    r.stops = a.stops;
    r.status = RideStatus.recording;
    current = r;
    _an = a;
    storedPoints = pts.length;
    await store.saveRide(r);
    onRecordingChanged?.call(true);
    notifyListeners();
  }

  /// Ends a ride left open without riding on: it's saved as it was.
  Future<void> closeUnfinished() async {
    final r = resumable;
    if (r == null) return;
    resumable = null;
    final pts = await store.points(r.id);
    final a = RideAnalyzer.replay(pts);
    r
      ..stats = a.stats
      ..stops = a.stops
      ..status = RideStatus.done
      ..end = pts.isEmpty ? r.start : pts.last.time;
    await store.saveRide(r);
    notifyListeners();
  }

  /// Ends and saves the ride. Returns it for the summary.
  Future<RideRecord?> end() async {
    final r = current;
    if (r == null) return null;
    _an!.finish();
    await _flush();
    r
      ..status = RideStatus.done
      ..end = lastFix?.time ?? _clock()
      ..stats = _an!.stats
      ..stops = _an!.stops;
    await store.saveRide(r);
    final last = lastFix?.point;
    current = null;
    _an = null;
    finished = r;
    onRecordingChanged?.call(false);
    onRideEnded?.call(r, last);
    notifyListeners();
    return r;
  }

  /// Battery under 5% and not charging: save and end the ride.
  Future<void> onBattery(int percent, bool charging) async {
    if (current != null && percent < 5 && !charging) await end();
  }

  void onFix(Fix f) {
    lastFix = f;
    final r = current, a = _an;
    if (r == null || a == null || r.status != RideStatus.recording) return;
    final v = a.add(f);
    if (v == FixVerdict.drop) return;
    if (f.mocked) r.mockLocation = true;
    if (!r.pointsDropped) {
      _buffer.add(TrackPoint.fromFix(f, gapBefore: v == FixVerdict.gap));
      r.pointCount++;
    }
    r.stats = a.stats;
    r.stops = a.stops;
    if (f.time.difference(_lastFlush ?? f.time) >= _flushEvery ||
        _buffer.length >= 30) {
      _lastFlush = f.time;
      unawaited(_flush());
    }
    if (f.time.difference(_lastSave ?? f.time) >= _saveEvery) {
      _lastSave = f.time;
      unawaited(store.saveRide(r));
      unawaited(_checkSpace());
    }
    notifyListeners();
  }

  Future<void> _flush() async {
    final r = current;
    if (r == null || _buffer.isEmpty) return;
    final batch = List.of(_buffer);
    _buffer.clear();
    await store.addPoints(r.id, batch);
    storedPoints += batch.length;
  }

  /// Every 5 minutes: under 500 MB free warns; under 100 MB keeps stats
  /// but stops storing track points.
  Future<void> _checkSpace({bool force = false}) async {
    final now = _clock();
    if (!force &&
        _lastSpaceCheck != null &&
        now.difference(_lastSpaceCheck!) < const Duration(minutes: 5)) {
      return;
    }
    _lastSpaceCheck = now;
    final free = await freeBytes?.call();
    if (free == null) return;
    lowStorage = free < lowSpaceBytes;
    final r = current;
    if (r != null && free < noPointsBytes && !r.pointsDropped) {
      r.pointsDropped = true;
      _buffer.clear();
    }
    notifyListeners();
  }

  // --- history ---

  Future<List<RideRecord>> history({int? limit, int offset = 0}) =>
      store.rides(limit: limit, offset: offset);

  Future<List<TrackPoint>> track(String id) => store.points(id);

  Future<void> delete(String id) async {
    await store.deleteRide(id);
    if (finished?.id == id) finished = null;
    notifyListeners();
  }

  Future<void> relabelStop(RideRecord r, int index, String label) async {
    if (index < 0 || index >= r.stops.length) return;
    r.stops[index].label = label.trim().isEmpty ? null : label.trim();
    await store.saveRide(r);
    notifyListeners();
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

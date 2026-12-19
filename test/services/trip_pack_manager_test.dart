import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ridedeck/core/geo.dart';
import 'package:ridedeck/core/nav/route.dart';
import 'package:ridedeck/dev/fixture_route.dart';
import 'package:ridedeck/services/map/place_store.dart';
import 'package:ridedeck/services/map/trip_pack.dart';
import 'package:ridedeck/services/map/trip_pack_manager.dart';

import '../fakes.dart';
import '../nav/corridor_test.dart' show longRoute;

PlannedTrip trip(String id, {List<GeoPoint>? line}) {
  final r = FixtureRoute.route();
  final route = line == null
      ? r
      : PlannedRoute(
          style: RouteStyle.fastest,
          profile: RouteProfile.motorcycle,
          shape: line,
          maneuvers: r.maneuvers,
          distanceM: 1,
          durationS: 1,
        );
  return PlannedTrip(
    id: id,
    destination: FixtureRoute.destination,
    routes: {RouteStyle.fastest: route},
    selected: RouteStyle.fastest,
    createdAt: DateTime(2026, 12, 19),
  );
}

void main() {
  late MemoryPlaceStore store;
  late FakeOfflineEngine engine;
  late FixedNetwork net;
  late TripPackManager m;

  setUp(() async {
    store = MemoryPlaceStore();
    engine = FakeOfflineEngine();
    net = FixedNetwork();
    m = TripPackManager(store: store, engine: engine, network: net);
    await m.load();
  });

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('on Wi-Fi a one-part pack downloads by itself, day and night', () async {
    final p = await m.prepare(trip('a'));
    await settle();
    await settle();
    expect(p.parts, hasLength(1));
    expect(p.isDone, isTrue);
    expect(engine.downloaded.length, p.parts.single.regions.length * 2);
    // Saved, so it survives a restart.
    expect((await store.packs()).single.isDone, isTrue);
  });

  test('on mobile data it waits for a tap', () async {
    net.wifi = false;
    final p = await m.prepare(trip('a'));
    await settle();
    expect(p.status, PackStatus.notStarted);
    expect(engine.downloaded, isEmpty);
    await m.downloadNext('a');
    expect(p.isDone, isTrue);
  });

  test('a long pack downloads one part per tap', () async {
    // A small part limit stands in for a very long route.
    m = TripPackManager(
      store: store,
      engine: engine,
      network: net,
      maxTilesPerPart: 300,
    );
    final p = await m.prepare(trip('long', line: longRoute(150)));
    expect(p.parts.length, greaterThan(1));
    await settle();
    expect(engine.downloaded, isEmpty, reason: 'several parts: no auto start');
    await m.downloadNext('long');
    expect(p.partsDone, 1);
    expect(p.status, PackStatus.partial);
  });

  test('a dropped connection resumes when the network is back', () async {
    net.wifi = false;
    final p = await m.prepare(trip('a'));
    engine.failNext = 1;
    await m.downloadNext('a');
    expect(p.status, PackStatus.failed);
    net.set(false);
    net.set(true);
    await settle();
    await settle();
    await settle();
    expect(p.isDone, isTrue);
  });

  test('progress and bytes are reported while downloading', () async {
    net.wifi = false;
    final p = await m.prepare(trip('a'));
    engine.gate = Completer<void>();
    final f = m.downloadNext('a');
    await settle();
    expect(p.status, PackStatus.downloading);
    expect(p.progress, greaterThan(0));
    expect(p.bytesDone, greaterThan(0));
    engine.gate!.complete();
    await f;
    expect(p.progress, 1);
  });

  test('deleting removes every map region', () async {
    final p = await m.prepare(trip('a'));
    await settle();
    await settle();
    final n = p.parts.single.regions.length * 2;
    await m.delete('a');
    expect(engine.deleted, hasLength(n));
    expect(await store.packs(), isEmpty);
  });

  test('auto-clean deletes packs ridden over 30 days ago', () async {
    await m.prepare(trip('old'));
    await m.prepare(trip('new'));
    await m.markRidden('old');
    await m.markRidden('new');
    m.pack('old')!.lastRideAt = DateTime(2026, 10, 1);
    final n = await m.autoClean(now: DateTime(2026, 12, 19));
    expect(n, 1);
    expect(m.pack('old'), isNull);
    expect(m.pack('new'), isNotNull);
  });

  test('warns when a download would leave under 500 MB', () async {
    final low = TripPackManager(
      store: store,
      engine: engine,
      network: FixedNetwork(wifi: false),
      freeBytes: () async => 501 * 1024 * 1024,
    );
    final p = await low.prepare(trip('a'));
    expect(await low.lowStorageFor(p), isTrue);
  });
}

import 'dart:async';

import 'package:ridedeck/core/geo.dart';
import 'package:ridedeck/services/map/trip_pack.dart';

/// Offline engine that "downloads" when told to.
class FakeOfflineEngine implements OfflineMapEngine {
  final List<GeoBounds> downloaded = [];
  final List<int> deleted = [];
  int _id = 0;

  /// When set, every download waits for this before finishing.
  Completer<void>? gate;

  /// Fail the next N downloads, as a dropped connection would.
  int failNext = 0;

  @override
  Future<int> download({
    required GeoBounds bounds,
    required String styleUrl,
    required double minZoom,
    required double maxZoom,
    required Map<String, dynamic> metadata,
    required void Function(double progress, int bytes) onProgress,
  }) async {
    onProgress(0.5, 1000);
    if (gate != null) await gate!.future;
    if (failNext > 0) {
      failNext--;
      throw Exception('connection dropped');
    }
    onProgress(1, 2000);
    downloaded.add(bounds);
    return ++_id;
  }

  @override
  Future<void> delete(int regionId) async => deleted.add(regionId);
}

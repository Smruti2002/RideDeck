import 'dart:async';

import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import '../../core/geo.dart';
import 'trip_pack.dart';

/// [OfflineMapEngine] backed by MapLibre's offline regions.
class MapLibreOfflineEngine implements OfflineMapEngine {
  static bool _limitSet = false;

  @override
  Future<int> download({
    required GeoBounds bounds,
    required String styleUrl,
    required double minZoom,
    required double maxZoom,
    required Map<String, dynamic> metadata,
    required void Function(double progress, int bytes) onProgress,
  }) async {
    if (!_limitSet) {
      // Each of our regions stays far below this; the default is lower than
      // a long route's part needs.
      await ml.setOfflineTileCountLimit(6000);
      _limitSet = true;
    }
    final done = Completer<void>();
    final region = await ml.downloadOfflineRegion(
      ml.OfflineRegionDefinition(
        bounds: ml.LatLngBounds(
          southwest: ml.LatLng(bounds.south, bounds.west),
          northeast: ml.LatLng(bounds.north, bounds.east),
        ),
        mapStyleUrl: styleUrl,
        minZoom: minZoom,
        maxZoom: maxZoom,
      ),
      metadata: metadata,
      onEvent: (e) {
        if (e is ml.InProgress) {
          onProgress(e.progress / 100, e.completedResourceSize);
        } else if (e is ml.Success) {
          if (!done.isCompleted) done.complete();
        } else if (e is ml.Error) {
          if (!done.isCompleted) done.completeError(e.cause);
        }
      },
    );
    try {
      await done.future;
    } catch (_) {
      // Keep what was fetched (MapLibre shares resources between regions, so
      // a retry won't fetch them again) but drop the broken region.
      await ml.deleteOfflineRegion(region.id);
      rethrow;
    }
    return region.id;
  }

  @override
  Future<void> delete(int regionId) => ml.deleteOfflineRegion(regionId);
}

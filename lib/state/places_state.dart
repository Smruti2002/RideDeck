import 'package:flutter/foundation.dart';

import '../core/nav/route.dart';
import '../services/map/place_store.dart';

/// Saved places (Home, Work, favourites) and recent places for Home and
/// Search. Everything here works offline.
class PlacesState extends ChangeNotifier {
  PlacesState(this.store);
  final PlaceStore store;

  Map<String, Place> saved = {};
  List<Place> recents = [];

  static const home = 'home', work = 'work';

  Future<void> load() async {
    saved = await store.savedPlaces();
    recents = await store.recents();
    notifyListeners();
  }

  Place? get homePlace => saved[home];
  Place? get workPlace => saved[work];

  /// Favourites in the order they were saved.
  List<MapEntry<String, Place>> get favourites => [
    for (final e in saved.entries)
      if (e.key != home && e.key != work) e,
  ];

  Future<void> save(String label, Place p) async {
    await store.savePlace(label, p);
    await load();
  }

  Future<void> addFavourite(Place p) => save(
    'fav:${p.point.lat.toStringAsFixed(5)},${p.point.lng.toStringAsFixed(5)}',
    p,
  );

  Future<void> remove(String label) async {
    await store.removePlace(label);
    await load();
  }

  bool isSaved(Place p) => saved.values.any(
    (s) =>
        (s.point.lat - p.point.lat).abs() < 1e-4 &&
        (s.point.lng - p.point.lng).abs() < 1e-4,
  );

  Future<void> addRecent(Place p) async {
    await store.addRecent(p);
    recents = await store.recents();
    notifyListeners();
  }
}

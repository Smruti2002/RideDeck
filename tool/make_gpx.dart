// Writes the fixture route as GPX tracks for the Android emulator's
// location player (Extended controls > Location > Routes > Import GPX).
//
//   dart run tool/make_gpx.dart
//
// Then run the app with fixture routing and play a track:
//
//   flutter run --dart-define=FIXTURE_ROUTING=true
import 'dart:io';

import 'package:ridedeck/dev/fixture_route.dart';

void main() {
  final out = Directory('test_data/gpx')..createSync(recursive: true);
  final files = {
    'fixture_on_route.gpx': FixtureRoute.gpx(
      FixtureRoute.ride(),
      name: 'RideDeck fixture: on route',
    ),
    'fixture_off_route.gpx': FixtureRoute.gpx(
      FixtureRoute.ride(leaveAtCorner: 2),
      name: 'RideDeck fixture: misses the right turn onto CMH Road',
    ),
  };
  for (final e in files.entries) {
    File('${out.path}/${e.key}').writeAsStringSync(e.value);
    stdout.writeln('wrote ${out.path}/${e.key}');
  }
}

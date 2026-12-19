# RideDeck

A glove-friendly handlebar dashboard for your phone: speed, clock, battery, navigation hand-off to Google Maps, music controls, rain lock and a heat watchdog. Later milestones add ride recording, group rides and safety features.

Design: [docs/SDD.md](docs/SDD.md). Android first (min Android 10, tested on realme 6 Pro); iPhone later. Solo features work offline; Firebase is only for group features (M3+).

## Status

**M1 · Dashboard** is implemented: glove-sized tiles, GPS speed and trip meter, Google Maps hand-off (two-wheeler or car), music controls via Android's media session, rain lock, day/night theme, keep-screen-on, heat watchdog.

**M1b · In-app map** is implemented: map screen and map tile, search with suggestions, saved places, Fastest/Fun/Simple routes, riding screen with route line and next-turn banner, ask before rerouting, offline trip packs, Google Maps as an optional button, and a search and routing proxy (Cloud Function with App Check) so the app holds no keys. Setup, emulator gate tests and the on-phone test list: [docs/M1b.md](docs/M1b.md).

**M2 · Ride capture** is implemented: recording in a foreground service (screen off), stats, stop and traffic detection, history with map replay, destination mode, GPX export, fuel log with learned km/l, bike profile, service reminders, parking spot, Tap to resume after a kill, app PIN, no cloud backup. Details and tests: [docs/M2.md](docs/M2.md).

**M2b · Solo safety and range kit** is implemented: home-safe check-in timer, crash detection and SOS by SMS (retried when there's no signal), manual SOS, emergency screen with medical ID, fuel range and next-pump warning, Food + WC stops, break reminders, places along the route saved with the trip pack. All texting is off until you add a contact. Details and tests: [docs/M2b.md](docs/M2b.md).

The repo is public: never commit keys. App settings go in `env/*.json` (ignored; see `env/example.json`), provider keys in Firebase Secret Manager.

## Setup

1. Install [Flutter](https://docs.flutter.dev/get-started/install) (stable 3.50.3 or newer; CI pins 3.50.3) and Android Studio with an Android SDK.
2. Use **JDK 21 or newer** for Android builds (the map library, maplibre_gl, compiles with Java 21; Gradle 9.5 and Android Gradle plugin 9.3 support JDK 17 to 25). Android Studio bundles a suitable JDK; to pick another, run `flutter config --jdk-dir=<path to JDK>`. Check with `flutter doctor -v`.
3. `flutter pub get`
4. `flutter analyze && flutter test`
5. Run with `flutter run --dart-define=FIXTURE_ROUTING=true` to try the map without any accounts, or with `--dart-define-from-file=env/dev.json` once the proxy is set up ([docs/M1b.md](docs/M1b.md)).

## Testing M1 on a Mac with the Android emulator

1. In Android Studio, create an emulator from Device Manager with the Google Play image on Android 11+ (Pixel profile is fine). Start it.
2. `flutter run` (pick the emulator). Grant the location permission when asked.
3. **Speed and trip meter:** in the emulator's `...` menu choose **Location**, open **Routes**, search or click two points to build a route, set speed (e.g. 40 km/h) and press **Play route**. The speed tile and trip distance should follow it. Tap the speed or trip tile to reset the trip.
4. **Navigation:** tap the map tile ("Where to?") and plan a ride (see [docs/M1b.md](docs/M1b.md)). **Open in Google Maps** on the route preview or in the riding screen's More menu hands off to Google Maps (the emulator needs the Play image with Maps; otherwise a browser opens). Toggle **Car mode** in Settings and check the route mode changes.
5. **Heat watchdog:** in the emulator's `...` menu choose **Battery** (temperature isn't simulated here). From a terminal, simulate thermal status instead: `adb shell cmd thermalservice override-status 3` (3 = severe, expect the red "PHONE HOT" banner, dimmed screen and a spoken warning); `adb shell cmd thermalservice reset` clears it.
6. **Rain lock:** tap **Rain lock**. Taps do nothing; hold the centre button for 2 seconds to unlock. Volume keys keep working.
7. **Music:** tap **Enable music**, allow RideDeck under notification access, return, and start any player (YouTube Music, Spotify). The tile shows title and buttons.
8. Rotate the emulator: layout switches between 2 and 4 columns. Toggle **Night theme**.

## Testing M1 on the realme 6 Pro

1. Enable Developer options and USB debugging, plug in, and run `flutter devices`, then `flutter run`.
2. Grant location. On realme, also open Settings > Battery > App battery management > RideDeck and set **Allow background activity** (M2 recording will depend on it).
3. Repeat the checks above. Extra real-phone checks: speed against another device or the bike's speedometer, glove tapping on all tiles, brightness and banner when the phone is warm in the sun while charging, and rain lock with a damp finger.
4. For a week of commutes (the M1 gate) use `flutter run --release` and note any wrong speed readings, missed taps or heat warnings.

## Project layout

- `lib/core` pure Dart logic with unit tests (heat levels, trip meter, `nav/` routes, banner, off-route, trip pack planning, `ride/` recording stats and stops, `fuel/` bike and fuel log)
- `lib/services` platform bridge, Google Maps hand-off, `map/` proxy client, saved places, offline trip packs
- `lib/state` dashboard, navigation and saved places state
- `lib/ui` screens and tiles; `ui/map` the MapLibre map
- `lib/dev` fixture route and services for tests and the emulator
- `functions/` the search and routing proxy (Cloud Function)
- `integration_test/` and `tool/emulator_gate.sh` the M1b emulator gate
- `android/.../MainActivity.kt` thermal status, battery temperature, media session, brightness, speech

## Limitations

- The dashboard's trip meter runs only while the app is on screen; recorded rides (M2) keep going with the screen off.
- The heat watchdog can't stop charging; it asks you to unplug.

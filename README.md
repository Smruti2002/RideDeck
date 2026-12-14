# RideDeck

A glove-friendly handlebar dashboard for your phone: speed, clock, battery, navigation hand-off to Google Maps, music controls, rain lock and a heat watchdog. Later milestones add ride recording, group rides and safety features.

Design: [docs/SDD.md](docs/SDD.md). Android first (min Android 10, tested on realme 6 Pro); iPhone later. Solo features work offline; Firebase is only for group features (M3+).

## Status

**M1 · Dashboard** is implemented: glove-sized tiles, GPS speed and trip meter, Google Maps hand-off (two-wheeler or car), music controls via Android's media session, rain lock, day/night theme, keep-screen-on, heat watchdog.

## Setup

1. Install [Flutter](https://docs.flutter.dev/get-started/install) (stable 3.50.3 or newer; CI pins 3.50.3) and Android Studio with an Android SDK.
2. Use **JDK 17 or newer** for Android builds (the project uses Gradle 9.5 and Android Gradle plugin 9.3, which support JDK 17 to 25). Android Studio bundles a suitable JDK; to pick another, run `flutter config --jdk-dir=<path to JDK>`. Check with `flutter doctor -v`.
3. `flutter pub get`
4. `flutter analyze && flutter test`

## Testing M1 on a Mac with the Android emulator

1. In Android Studio, create an emulator from Device Manager with the Google Play image on Android 11+ (Pixel profile is fine). Start it.
2. `flutter run` (pick the emulator). Grant the location permission when asked.
3. **Speed and trip meter:** in the emulator's `...` menu choose **Location**, open **Routes**, search or click two points to build a route, set speed (e.g. 40 km/h) and press **Play route**. The speed tile and trip distance should follow it. Tap the speed or trip tile to reset the trip.
4. **Navigation:** tap **Navigate**, type a place. Google Maps opens (emulator needs the Play image with Maps; otherwise a browser opens). Toggle **Car mode** in Settings and check the route mode changes.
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

- `lib/core` pure Dart logic with unit tests (heat levels, trip meter)
- `lib/services` platform bridge and Google Maps hand-off
- `lib/state` dashboard state
- `lib/ui` screens and tiles
- `android/.../MainActivity.kt` thermal status, battery temperature, media session, brightness, speech

## Limitations in M1

- The speed and trip meter run only while the app is in the foreground. The background foreground-service recorder arrives in M2.
- The heat watchdog can't stop charging; it asks you to unplug.

# M1b · In-app map: setup and testing

M1b adds the in-app map: Home, Search, Route preview, the riding screen with the next-turn banner, Just ride, saved places, Fastest/Fun/Simple routes, ask-before-rerouting, offline trip packs and Google Maps as an optional button. Search and routing go through one Cloud Function (the proxy) that holds the provider keys, so the app ships with none.

**The repo is public. Never commit keys.** Real settings live in `env/*.json` (ignored by git, except `env/example.json`) and in Firebase Secret Manager. CI fails if a Google API key, private key, `google-services.json` or `env/*.json` file is committed.

## 1. Try it without any accounts (fixture mode)

The app has a built-in fixture route in north-east Bengaluru with every kind of turn (left, right, bear right, a roundabout exit, keep left with lanes, arrival). Search and routing use it instead of the proxy:

```sh
flutter run --dart-define=FIXTURE_ROUTING=true
```

Search for "Hennur" to get **Hennur Cafe**. The map tiles come from OpenFreeMap and need no key.

## 2. Set up the proxy (once per Firebase project)

1. Create a Firebase project (one for development, later one for production) and switch it to the **Blaze** plan (Cloud Functions needs it; the proxy stays inside the free allowance for testing). Install the Firebase CLI: `npm install -g firebase-tools`, then `firebase login`.
2. In the Firebase console add an **Android app** with package `app.ridedeck.ridedeck`. You don't need to download `google-services.json`. Note the app's **API key, App ID, sender ID and project ID** from Project settings.
3. **App Check:** Firebase console → App Check → register the Android app with **Play Integrity** (add your signing key's SHA-256 in Project settings first). For the emulator and debug builds, use the debug provider (step 5).
4. **Provider keys** (stay in Secret Manager, never in the app or the repo):
   - Search: a [Geoapify](https://www.geoapify.com/) key. Set a hard daily cap in the Geoapify dashboard.
   - Routing: a [Stadia Maps](https://stadiamaps.com/) key (hosted Valhalla). Set a hard cap there too.

   ```sh
   firebase functions:secrets:set GEOAPIFY_KEY --project <project-id>
   firebase functions:secrets:set VALHALLA_KEY --project <project-id>
   ```
   For a self-hosted Valhalla, set `VALHALLA_URL` to your server and `VALHALLA_SUFFIX` to empty when deploy asks for them, and give `VALHALLA_KEY` any value.
5. Deploy: `cd functions && npm ci && cd .. && firebase deploy --only functions --project <project-id>`. The function is `ridedeckApi` in `asia-south1`; copy its URL from the deploy output.
6. Create `env/dev.json` from `env/example.json` with the URL and the Firebase values. For the emulator set `"APP_CHECK_DEBUG": "true"`.
7. Run: `flutter run --dart-define-from-file=env/dev.json`. With the debug provider, logcat prints a line like `Enter this debug secret into the allow list in the Firebase Console for your project: …`. Add that token under App Check → Apps → ⋮ → Manage debug tokens. Search and routes then work.

Every proxy call must carry a valid App Check token; without one it answers 401. Only the local Functions emulator can skip the check, and only if `functions/.env.local` (ignored by git) contains `RIDEDECK_ALLOW_NO_APP_CHECK=true`. Then point the app at it with `"PROXY_URL": "http://10.0.2.2:5001/<project-id>/asia-south1/ridedeckApi"` (plain http is accepted only for 10.0.2.2/localhost and only in debug builds).

What the proxy does: checks App Check, rate-limits per install (60 suggestions, 12 routes a minute), caches results (search 24 h, routes 10 min), rounds the location bias to about 1 km, forwards no rider, install or IP identifier, and never logs queries. Tests: `cd functions && npm test`.

## 3. Emulator gate tests (Android Studio emulator)

Unit and screen tests run anywhere: `flutter test` (they include the search debounce, off-route logic, banner text, trip pack splitting and every screen at four phone sizes).

The emulator gate runs the real app with the real MapLibre map, real offline downloads and real network detection, and simulates GPS by feeding the fixture route one fix per GPS second:

1. Start an emulator with a **Google Play** image, Android 11 or newer, with internet.
2. Run `tool/emulator_gate.sh` (or `flutter test integration_test/m1b_gate_test.dart -d emulator-5554`).

It checks:

| Test | What passes |
| --- | --- |
| Route preview | Fastest, Fun and Simple shown |
| Mock GPS route | The banner shows the right next turn after every corner, in order, then "You've arrived" |
| Off route | "Off route. New route?" appears 10 s after leaving the line (not before), buttons ≥ 60 px, Yes reroutes |
| Flight mode | The trip pack downloads, the script turns flight mode on, then the whole route is ridden with no network: no warning, every banner right, no routing calls |
| Offline search | Search says there's no connection and keeps saved places |

The script switches flight mode with `adb shell cmd connectivity airplane-mode enable|disable` when the test asks, and saves screenshots to `build/gate/`. Without the script, switch flight mode on yourself when the log prints `RIDEDECK_GATE: flight-mode on` (you have 2 minutes).

**Real GPS path (manual):** `dart run tool/make_gpx.dart` writes `test_data/gpx/fixture_on_route.gpx` and `fixture_off_route.gpx`. Run `flutter run --dart-define=FIXTURE_ROUTING=true`, plan the ride to Hennur Cafe, start it, then either import the GPX in the emulator's **⋯ → Location → Routes** and press Play, or run `tool/emulator_gate.sh replay test_data/gpx/fixture_on_route.gpx`. The off-route file misses the right turn onto CMH Road; expect "New route?" about 10 seconds later.

## 4. On-phone tests (the M1b gate, on the realme 6 Pro)

Use a release build: `flutter run --release --dart-define-from-file=env/dev.json` (with your debug token allowed, or Play Integrity set up).

**A. 10 real trips.** Plan each one in RideDeck (mix of commutes and unfamiliar places, at least two with a roundabout and one at night). For every trip note:
- [ ] The banner was correct at **every** turn (arrow, street, distance counting down). Note the time and place of any wrong or late banner.
- [ ] Missing a turn on purpose once: "New route?" came after about 10 seconds, and Yes gave a sensible new route.
- [ ] Fun and Simple looked right (Fun took curvy roads and no broken or unpaved roads; Simple stayed on main roads).
- [ ] The map stayed readable in sun and the night theme switched on at sunset.
- [ ] Glove taps worked on Fuel, More, Music and Rain lock; with Rain lock on, the map, banner and speed kept updating.

**B. One 100 km+ ride offline.**
1. At home on Wi-Fi, plan the ride and wait for **Map saved for offline ✓** on the route preview. A long ride may have several parts; tap Download for each part until all show saved.
2. Turn on **flight mode** before leaving (GPS still works in flight mode).
3. Ride it. Pass if the map shows along the whole route, every turn's banner is right, and the app never asks for a network. Note any blank map area (and roughly where) or wrong banner.

## Notes and known gaps

- **Multi-part trip packs need one tap per part.** OpenFreeMap's terms say each download over its 3,000-tile/50 MB limit must be started by the user, so a route that splits shows "Save map part 2 of 3" with its own Download button instead of one automatic progress bar as the SDD describes. A pack under the limit downloads on Wi-Fi by itself; because OpenFreeMap tiles stop at zoom 14 (the map draws zoom 15 from them), even Manali to Leh fits in one part in the planner tests.
- **Night map style** uses OpenFreeMap's `dark` style URL; check it looks right on the road.
- **Saved data** uses `sqflite` (plain SQLite) instead of `drift`; the tables are small and simple.
- **Provider URLs** come from a built-in allow-list today; reading them from Remote Config comes with Firebase in M3.
- Not in M1b (per the SDD): SOS, Food + WC stops and fuel/rest-stop data inside trip packs (M2b), voice guidance and offline rerouting (M5), switching to the night style in tunnels.

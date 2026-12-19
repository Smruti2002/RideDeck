# RideDeck: product and software design document

Dec 14, 2026 · @Smruti · revised Dec 19, 2026 as one product document: in-app map, solo safety and range kit, group rides, security, scale, data and the riding screen

## Product summary

**RideDeck** turns a phone on the handlebar into a glove-friendly riding dashboard with its own map, keeps solo riders safe and fuelled, and lets a group of riders see each other live. It runs on a spare phone or the rider's main phone, on Android first. Internet comes from the phone's own data or a Bluetooth tether to the rider's main phone, and every solo feature keeps working without it.

**Positioning: solo-first and handlebar-first, with group rides built on top.** Asteride already offers live group tracking and SOS inside a group ride, so group tracking alone doesn't set RideDeck apart. Nobody in India combines a dashboard that stays on screen, a built-in two-wheeler map, solo safety that works by plain SMS, and a fuel-range warning. CoRoute gives away crash detection and SMS SOS, so the pitch is "safety built into the dashboard you already ride with", not crash detection on its own. Every solo feature is designed so it becomes a group feature with little extra work. Market research: [RideDeck solo-ride features: research and priorities](https://claude.ai/artifact/DuvffusjZ1WaVVD3xeE7uo).

**Goals**

- A dashboard usable with gloves at a glance: speed, next turn, music, time, battery, fuel range.
- A map built into the app: search with suggestions, two-wheeler routes (fastest, fun and curvy, or simple main roads) and riding with the route on screen, so riders don't leave the dashboard.
- Reliable ride capture: distance, speeds, stops, replay and unlimited history on the phone.
- A free solo safety and range kit: "home safe" check-in timer, crash detection and SOS by SMS, an emergency screen, and a warning when the next pump is beyond the bike's range.
- Group rides on the same map: live positions of every rider, gap alerts, a shared route, quick messages and an end-of-ride roll call.
- Safe by design: no stranger can join or follow a ride, location is shared only during a ride, and rider data follows India's DPDP Act.
- Later: AI ride analysis and planning, voice turn-by-turn, and, with separate consent, aggregated insights for restaurants and hotels on riding routes.
- Android first, built so an iPhone version doesn't need a rewrite.

**Non-goals for now**

- Live traffic. No open routing service has it, so an optional "Open in Google Maps" button stays for traffic-heavy trips.
- Building our own map engine or collecting our own map data. We don't need to: the map is drawn by MapLibre (an open-source map library we embed in the app), the roads and places come from OpenStreetMap, and search and routes come from hosted services (see Maps, search and routing). What is ours is the screens, styling and riding features on top.
- A family locator or "always share" feature. Location is shared only during a ride the rider started.
- Auto-start on bike power (many riders use their main phone).
- Our own music streaming. Group listening uses Spotify Jam.
- Play Store launch and monetisation. These wait until riders on Reddit have tried it.

**Product principles**

1. **Glance and gloves first.** Every riding screen works at arm's length. The dashboard keeps tiles of at least 25% of the screen; the map screen keeps every target at least 52 px with 8 px between them, and shows no more than six controls.
2. **Solo never needs our servers.** Dashboard, map with downloaded areas, recording, check-in timer and crash SMS work with no account and no backend.
3. **Group is built on solo.** The group map is the solo map with more dots; the shared route is the solo route; the roll call is the check-in timer.
4. **Private by default.** Nothing about a rider leaves the phone unless they turned on a feature that needs it, for this ride. Every feature that tells family or contacts anything (check-in texts, crash and SOS texts, the family live link) is optional and off until the rider sets it up.
5. **Free core.** Everything in this document's first four milestones is free to riders.

## Users and key scenarios

| Rider | Scenario | What the app does |
| --- | --- | --- |
| Daily commuter | City ride to work | Dashboard with speed, picks a saved place, simple main-roads route on the in-app map, music tile, ride logged in the background |
| Solo weekend rider | Early ride to a sunrise point | Fun curvy route, destination mode with ETA vs sunrise, check-in timer tells home if they don't arrive, stops detected, summary on arrival |
| Solo tourer | Manali to Leh | Downloads an offline trip pack, gets warned that the next pump is 340 km away and beyond range, crash SOS works by SMS where there's no data |
| Group ride leader | Sunday ride with 8 friends | Creates a room, approves each rider who asks to join, plans and shares the route, sees everyone live, gets gap alerts, sees who reached home |
| Group member | Joins from their normal phone | Scans the code, waits for approval, appears on the map, gets alerts and quick messages, can snooze alerts, leaves with one tap |
| Rider's family (only if the rider opts in) | Wants to know they're safe | Only if the rider has added them as a contact and turned the feature on: gets an SMS if the check-in timer runs out or a crash is detected, and can open a live link the rider chose to share for one ride. Without that, family hears nothing from the app. |
| Any rider | After a ride | Ride summary, map replay, shareable ride card, optional AI analysis and suggestions for next time |
| Any rider | Crash or breakdown | Crash detection or SOS texts emergency contacts with the location and alerts the group; emergency screen shows 112, nearest hospital and mechanic |

## Feature catalogue

Every planned feature, where it belongs and what it needs. "Solo" features work without our backend; "Group" features need Firebase. Milestones are defined under Milestones.

| Area | Feature | Solo or group | Milestone | Needs our backend |
| --- | --- | --- | --- | --- |
| Dashboard | Glove tiles: speed, clock, battery, music, call home, nearest fuel | Solo | M1 (done) | No |
| Dashboard | GPS speedometer, analog gauge, trip meter, minimal riding view | Solo | M1 (done) | No |
| Dashboard | Rain lock, day and night themes, keep screen on | Solo | M1 (done) | No |
| Dashboard | Rain lock that keeps the map, next turn and speed visible; night theme at sunset and in tunnels | Solo | M1b | No |
| Dashboard | Heat watchdog | Solo | M1 (done) | No |
| Dashboard | Music controls for any player | Solo | M1 (done) | No |
| Dashboard | Map tile with next turn; fuel range tile | Solo | M1b, M2b | No |
| Map | In-app map with follow mode, day and night styles | Solo | M1b | No (search and routing proxy only) |
| Map | Search with suggestions, saved and recent places | Solo | M1b | Proxy |
| Map | Two-wheeler route preview with ETA and alternatives | Solo | M1b | Proxy |
| Map | Riding with route line and next-turn banner | Solo | M1b | No |
| Map | Riding screen: turn banner, alert slot, control panel, swipe-up ride sheet | Solo | M1b | No |
| Map | One-tap fuel stop on the route, with undo | Solo | M1b (pump search), M2b (range) | No |
| Map | One-tap food and washroom stop on the route, with undo | Solo | M2b | No |
| Map | Speed-limit sign and lane hints where OpenStreetMap has them | Solo | M1b | No |
| Map | Ask before rerouting | Solo | M1b | No |
| Map | Route styles: Fastest, Fun (curvy), Simple (main roads, fewer turns) | Solo | M1b | Proxy |
| Map | Offline area download | Solo | M1b | No |
| Map | Offline trip pack: whole route corridor downloaded before the ride starts | Solo | M1b | No |
| Map | Trip pack places: pumps, rest stops and restaurants with washrooms, hospitals, police, mechanics along the route | Solo | M2b | No |
| Map | Rider ratings for stops: clean washroom, women-friendly, safe parking | Solo and group | M3 | Yes |
| Map | Google Maps hand-off for live traffic | Solo | M1 (done) | No |
| Ride capture | Start, pause, end; foreground recording | Solo | M2 | No |
| Ride capture | Stats, stop and traffic-time detection, replay, history | Solo | M2 | No |
| Ride capture | Destination mode with sunrise and sunset countdown | Solo | M2 | No |
| Ride capture | GPX export, fuel log, service reminders, parking spot | Solo | M2 | No |
| Ride capture | Backup to Google Drive or our cloud | Solo | M3 | Optional |
| Safety | Home-safe check-in timer by SMS | Solo | M2b | No |
| Safety | Crash detection and SOS by SMS, manual SOS | Solo | M2b | No |
| Safety | Emergency screen: 112, nearest hospital, police, mechanic, medical ID | Solo | M2b | No |
| Safety | Fuel range and next-pump warning | Solo | M2b | No |
| Safety | Break reminders pointing to the next good rest stop | Solo | M2b | No |
| Safety | Family live link (web page, no app needed) | Solo | M3 | Yes |
| Group | Rooms by code, QR or link, leader approves each join | Group | M3 | Yes |
| Group | Live group map, last seen | Group | M3 | Yes |
| Group | Gap alerts, snooze and mute | Group | M4 | Yes |
| Group | Leader's shared route and trip pack | Group | M4 | Yes |
| Group | Quick messages read aloud, regroup pin | Group | M4 | Yes |
| Group | End-of-ride roll call (who reached home) | Group | M4 | Yes |
| Group | Pack fuel view: lowest range in the group | Group | M4 | Yes |
| Group | Crash and SOS alerts to the group | Group | M4 | Yes |
| Planning | Weather along the route at your arrival time | Solo and group | M5 | Proxy |
| Planning | AI ride analysis and next-ride planning | Solo | M5 | Yes |
| Navigation | Voice turn-by-turn with rerouting | Solo and group | M5 | Proxy |
| Extras | Shareable ride card and journal | Solo and group | M5 | No |
| Extras | Round-trip loop generator ("I have 2 hours") | Solo | Later | Proxy |
| Extras | Lean angle and braking stats | Solo | Later | No |
| Extras | Community routes | Group | Later | Yes |
| Voice | Group voice room, Spotify Jam shortcut | Group | M6 (optional) | Yes |
| Business | Aggregated insights for restaurants and hotels (separate consent) | n/a | Later | Yes |
| Platform | iPhone version | n/a | After Android is stable | n/a |

## Feature details

### Dashboard (M1, done)

- Home screen of huge glove-sized tiles: speed, clock, battery, navigation, music, call home, nearest fuel. Layout switches between 2 and 4 columns with rotation.
- GPS speedometer with an analog gauge, trip meter, and a minimal riding view.
- Music controls for any player (Spotify, YT Music, local files) through Android's media session.
- Rain lock: ignores wet-screen touches; hold the centre button for 2 seconds to unlock; volume buttons still work. From M1b it locks only the buttons: the map, next turn and speed stay fully visible and keep updating, and SOS still works by its 3-second hold.
- Day and night themes, keep-screen-on while riding, heat watchdog (see Key algorithms).
- Travel mode toggle: two-wheeler by default, car when switched, so the app also works as a car dashboard.
- M1b adds a map tile with the next turn; M2b adds a fuel range tile.

### Map, search and navigation (M1b)

- Map screen built into the app (MapLibre, OpenStreetMap vector tiles), day and night styles matching the dashboard, rider's position and heading, follow mode that keeps the bike centred and the road ahead visible.
- Search box with suggestions as you type, biased to the rider's location. Recent searches, saved places (Home, Work, favourite spots) and "nearest fuel" come from the same search service. Long-press the map to drop a pin.
- Route preview with distance and ETA, and three styles: **Fastest**, **Fun** (curvier roads, staying off unpaved surfaces) and **Simple** (main roads, fewer turns). Car routes when the travel toggle says so.
- Riding with the route: the route line stays on the map, with a big next-turn banner (arrow, distance, street name) and remaining distance and ETA.
- **Ask before rerouting:** when the rider leaves the route, the app shows a big "New route?" prompt instead of silently changing it. Riders can switch to automatic rerouting in Settings.
- "Open in Google Maps" stays as a secondary button for live traffic.
- **Offline trip pack, downloaded before the ride.** When a route is planned, the app downloads the map for the whole route corridor before the ride starts, together with the route itself, its turn instructions and the alternatives. It does this automatically on Wi-Fi or with one tap on mobile data, and shows the size first. The ride's Start button shows "Map saved for offline" with a tick once it's done. If the rider starts before the download finishes, they get a warning that parts of the route won't show without a signal. From M2b the pack also holds pumps, hospitals, police and mechanics along the route.
- Saved places, recent searches and every downloaded trip pack work offline. Searching for a new place needs a connection.

### Riding screen (M1b)

The screen a rider sees once they press Start on a route. Mockups: [RideDeck riding screen with map](https://claude.ai/artifact/1LHBqD7APDzsXd3Fkn59mP). Portrait and landscape use the same zones; in landscape the turn banner and speed sit in a left column, the map in the middle and the buttons in a right column.

- **Turn banner (top).** Arrow, distance, road name, a bar that empties as the turn gets closer, and the turn after it ("then right in 120 m"). This is the only thing a rider should need to read at speed. Lane hints ("Keep left for flyover", "Take the service road") from OpenStreetMap `turn:lanes` where the data has them.
- **Map (middle).** Heading-up, the bike low on the screen so more road ahead shows, auto-zoom by speed (closer in towns, further out on highways) and before each turn. Pins only for things the rider can act on: the pump the Fuel button points to, the food stop, group riders. Map gestures are off above 10 km/h so a wet glove can't pan it away; after a pan while stopped, it re-centres by itself after 8 seconds.
- **Status chips (under the banner).** GPS quality, offline map saved, battery and charging, check-in deadline ("Home by 11:15"), and the group count in a group ride. A heat chip appears only at Warm and above.
- **Alert slot (under the banner).** One alert at a time, by priority: crash countdown, SOS, group gap, off route ("New route?"), fuel range, heat, break reminder. Every alert has two buttons at least 60 px tall. Alerts are also spoken through the helmet.
- **Control panel (bottom).** Speed with the speed-limit sign (from OpenStreetMap `maxspeed` where present; shown only, no warning sound by default), arrival time and distance left, then Fuel, Food + WC, Music and Rain lock.
- **SOS** stays on the map at all times; hold 3 seconds.
- **Swipe up on the panel** for less-used actions: End ride, Call home, Extend check-in, Open in Google Maps, Settings. This keeps the riding view to six controls.
- **Fuel button.** Shows its answer before it's tapped: pump name, distance, "on route" or "+N min", and range. One tap adds the pump as a stop; the tile turns orange and says "Tap to undo (6 s)". No list to read while riding; a long-press shows the next three options. How the pump is picked is under Key algorithms > Fuel range.
- **Food + WC button.** Shows the next good rest stop with a **WC ✓** badge (confirmed) or **WC ?** (likely), its distance and the extra time. Same one tap to add, tap again to undo. How the stop is picked is under Key algorithms > Rest stops.
- **Night theme** switches by itself at sunset and in tunnels, with the dark map style.
- **Group ride** uses the same screen: rider dots on the map, the group count chip, and gap alerts in the alert slot with "Drop regroup pin" and "Snooze 10 min".

### Ride capture and history (M2)

- Start, pause and end a ride. Recording runs in a foreground service with a notification, so it survives the screen locking.
- Per ride: distance, moving and stopped time, traffic time, average and moving-average speed, max speed, elevation gain.
- Automatic stop detection with place, time and duration.
- Map replay of the route with stops marked, on the same in-app map. Unlimited ride history on the phone.
- Destination mode: ETA, sunrise or sunset countdown, arrival summary.
- GPX export. Fuel and mileage log (which also teaches the app the bike's real km per litre), service reminders, saved parking spot.
- Bike profile: name, type (motorcycle or scooter, which picks the routing profile), tank size, reserve.

### Solo safety and range kit (M2b, no backend)

Every feature here that contacts someone else (check-in timer, crash and SOS texts, family live link) is optional: off until the rider adds contacts and turns it on, and each can be switched off on its own. The fuel range, emergency screen and rest stops work with no setup. These come right after ride capture because a solo rider's biggest worry is that nobody knows when something goes wrong, often where there's no data signal. They use SMS and the phone alone.

- **Home-safe check-in timer.** When a ride starts with a destination, the app sets an expected arrival (ETA plus a buffer the rider picks, 30 minutes by default). If the rider hasn't ended or extended the ride by then, the app asks loudly for 2 minutes, then texts the chosen contacts: "Rahul hasn't checked in from his ride. Last location: [map link], 14:32." Ending the ride at the destination sends nothing (or an optional "reached safely" text).
- **Crash detection and SOS by SMS.** A hard impact plus a sudden stop starts a loud 30-second countdown with a huge Cancel button. With no answer, the app texts emergency contacts the location and a map link, repeats the location every 5 minutes for 30 minutes, and keeps the screen on with the emergency screen. A manual SOS is a 3-second hold on the SOS tile. In a group ride the same alert also goes to the group (M4).
- **Emergency screen.** One tap to call 112, nearest hospital, police station and bike mechanic (from OpenStreetMap, saved in the trip pack for offline use), and a medical ID (blood group, allergies, emergency contact) readable by a bystander without unlocking.
- **Fuel range and next-pump warning.** Range = (fuel left) × (km per litre learned from the fuel log). Fuel left starts from the last fill and drops with distance ridden. On a route, the app finds pumps along it from OpenStreetMap and warns early: "Next pump in 340 km; range about 210 km. Fill up at Tandi (12 km)." The fuel tile shows range in km.
- **Break reminders.** After about 2 hours of riding without a stop, suggests a break and points to the next good rest stop along the route (see Rest stops).
- **Rest stops on the route.** The trip pack saves fuel pumps and a short list of good rest stops along the route: larger restaurants, highway food plazas and pumps with clean washrooms, so every rider, including women riders, knows where the next decent washroom is. Each stop shows distance ahead, washroom status and rider ratings. Details under Key algorithms > Rest stops.

**Later in the kit:** the **family live link** (M3, optional, created by the rider for one ride at a time), a web page family opens without the app, showing position and nearest place for this ride only, ending with the ride; and the places layer of the **offline trip pack** (M2b): pumps, hospitals, police and mechanics along the route, saved with the map the pack already holds from M1b.

### Group rides (M3 and M4)

- No sign-up to ride: each phone gets an invisible anonymous ID plus a display name. Google sign-in is optional, for cloud backup.
- Create a room and share a code, QR or link. **Joining is a request the leader approves.** Leader and optional co-leader roles.
- Every member sees the same live map of the whole group, on the same map as solo riding, with "last seen" for anyone offline.
- Leader plans the route (any route style) and shares it, with an optional trip pack, so everyone rides the same line with the same next-turn banner.
- Gap alerts with configurable distance, snooze for 10 minutes or mute for the ride.
- Quick messages ("fuel stop", "need a break", "regroup here") read aloud through the helmet, regroup pin.
- **Pack fuel view:** the leader sees the lowest range in the group and plans the fuel stop for that bike.
- **End-of-ride roll call:** each rider's check-in timer reports "reached home" to the group; the leader sees who hasn't.
- Crash and SOS alerts go to the group as well as by SMS.
- Location sharing stops the moment a rider ends their ride or leaves, and ends for everyone when the room closes.

### Planning, AI and extras (M5 and later)

- Weather along the route: rain and temperature at the time the rider will reach each part of it.
- AI ride analysis: summary of the ride, patterns across rides, suggested food and fuel stops for a planned route.
- Voice turn-by-turn and rerouting through the helmet headset (Ferrostar or our own guidance on Valhalla's instructions), once the M1b route view has proven itself on real rides.
- Shareable ride card: map, stats and stop photos as one image, with a group version showing everyone's tracks.
- Later: round-trip loop generator, lean angle and braking stats, community routes and stop ratings.

### Voice (M6, optional)

- Group voice room over the internet, heard through each rider's helmet Bluetooth.
- Group music through Spotify Jam, launched from the app, not built in.

## Architecture

```mermaid
flowchart LR
  subgraph Phone["Handlebar phone (Flutter app + Kotlin plugins)"]
    UI[Dashboard, map and safety screens]
    REC[Ride recorder<br/>foreground service]
    SAFE[Safety engine<br/>crash, check-in, SOS]
    MAPS[MapServices<br/>tiles, search, routing]
    DB[(SQLite: rides, places,<br/>contacts, fuel log)]
    SYNC[Group and sync client]
  end
  MUSIC[Music players] <-- media session --> UI
  SMS[[Phone's SMS]] <-- SAFE
  TILES[OpenFreeMap tiles]
  PROXY[Search and routing proxy<br/>Cloud Function + App Check]
  GEO[Geoapify / Photon]
  VAL[Valhalla]
  FB[(Firebase: Auth, Firestore,<br/>Realtime DB, Functions, FCM)]
  WEB[Family live link page]
  MAPS --> TILES
  MAPS --> PROXY --> GEO
  PROXY --> VAL
  SYNC --> FB --> WEB
  REC --> DB
  SAFE --> DB
```

**On the phone.** One Flutter app with Kotlin plugins, split into modules that don't reach into each other:

| Module | Owns | Depends on |
| --- | --- | --- |
| `core` | Pure Dart logic: trip meter, heat levels, stop detection, gap alerts, crash detector, fuel range, check-in timer | Nothing (fully unit-tested) |
| `services/location` | GPS stream, mock-location flag, foreground service | Kotlin plugin |
| `services/map` | `MapServices`: tiles, search, routing, offline packs | Proxy, OpenFreeMap |
| `services/safety` | SMS sending, alarm, emergency contacts, medical ID | Phone's SMS, `core` |
| `services/group` | Rooms, live locations, pushes, family link | Firebase |
| `services/platform` | Thermal status, battery temperature, media session, brightness, speech | Kotlin plugin |
| `data` | SQLite (drift) schema, migrations, backup | None |
| `state` and `ui` | Screens and tiles | All of the above through interfaces |

**On our side.** A search and routing proxy (one Cloud Function) from M1b. Firebase from M3: Auth, Firestore, Realtime Database, Cloud Functions, Cloud Messaging, and a small static page for the family live link. Separate Firebase projects for development, staging and production.

**Key flows**

1. **Plan and ride a route (solo, M1b).** Rider types → debounced `suggest` through the proxy → picks a place → `route` with the chosen style → route and maneuvers saved in SQLite → map follows GPS and the banner reads the next maneuver from the saved route, with no network needed.
2. **Crash SOS (solo, M2b).** Recorder feeds speed and sensors to the crash detector → countdown → SMS to each contact through the phone's own SMS → repeat every 5 minutes → in a group ride, also a push through Firebase. No step needs mobile data.
3. **Join a group ride (M3).** Rider enters a code → Cloud Function checks App Check, rate limit and code → member added as "waiting" → leader taps Accept → function mirrors membership to the Realtime Database → rider's phone starts writing its live location.
4. **Roll call (M4).** Each rider's check-in timer ends at home → their phone marks "reached" in the room → the leader's list updates; anyone still missing after the buffer gets a call button.

## Tech stack

| Part | Choice | Why |
| --- | --- | --- |
| App framework | Flutter (Dart) | One codebase for Android now and iPhone later |
| Platform code | Kotlin plugins | Foreground location service, media session, thermal status, sensors |
| Map in the app | MapLibre Native via `maplibre_gl` | Open source, vector tiles, offline regions, our own styling; one map for navigation, group riders, replay and stops |
| Map tiles | OpenFreeMap (OpenStreetMap data) | No key, no request limits, commercial use allowed; can self-host later |
| Search with suggestions | Geoapify autocomplete first (OpenStreetMap data); Photon self-hosted later; Ola Maps only as a display-time search option | OSM data is ODbL, which lets us keep and use results; Ola's terms bar mixing its data with other datasets and building other products on it |
| Routing | Valhalla (`motorcycle` and `motor_scooter` profiles), hosted first | Only open router with real two-wheeler profiles; MIT licence; can self-host or run on the phone later |
| Live traffic | Google Maps app (optional hand-off) | Open data has no traffic |
| Local storage | SQLite (drift) | Rides and track points offline |
| Proxy | One Cloud Function with App Check (M1b) | Holds search and routing keys, rate-limits, caches |
| Backend | Firebase (M3) | Auth, live data, functions and push in one service with a free allowance |
| Emergency messages | The phone's own SMS | Works with no data signal and no backend |
| Weather | Open-Meteo (paid plan once on the Play Store) | Free tier is non-commercial only |
| Target device | realme 6 Pro (Android 11) first; minimum Android 10 | Thermal status API needs Android 10 |

## Maps, search and routing

Full comparison and sources: [map-options.md](map-options.md).

**Why this stack.** osmdroid is archived and Android-only. OsmAnd is GPLv3 and its Play Store use needs OsmAnd's written permission. Organic Maps' code is Apache 2.0, but it is a whole C++ app rather than an embeddable map, and its map files have a non-free licence since August 2025. MapLibre is the open map engine both web and mobile apps embed, and its Flutter plugin is published by MapLibre itself.

**One interface, swappable providers.** The app calls a small `MapServices` layer with three parts, each with a provider behind it that can change without touching screens:

| Part | Call | First provider | Fallback or later |
| --- | --- | --- | --- |
| Tiles and style | Style URL | OpenFreeMap | Self-hosted PMTiles on cloud storage |
| Search | `suggest(text, near)`, `place(id)`, `reverse(lat, lng)` | Geoapify | Self-hosted Photon for India; Ola Maps for display only |
| Routing | `route(from, to, via, profile, style)` | Valhalla on a hosted plan (Geoapify or Stadia) | Self-hosted Valhalla with an India extract |

Provider URLs come from remote config, not the app build, so a provider can be switched or blocked without an app update; the app only accepts URLs on a built-in allow-list. Keys never ship in the app or in remote config (both can be read by anyone with the APK): from M1b, search and routing calls go through a thin proxy that holds the keys, checks App Check, rate-limits and caches popular results (see Security and privacy).

**Search rules.** Suggestions start at 3 characters with a 300 ms pause, at most one request in flight, biased to the rider's location and India. Results are cached for the session. The public Nominatim server is never used for suggestions (its policy forbids it) and only for stop names through our cache at under 1 request a second.

**Route rules.** Two-wheeler routes use Valhalla's `motorcycle` profile (or `motor_scooter` if the bike profile says scooter), car routes use `auto`. The route comes back with maneuvers (turn type, street, distance), which drive the next-turn banner. Off-route is more than 50 m from the line for 10 seconds; the app then asks "New route?" (or re-routes automatically if the rider chose that), fetching at most once every 30 seconds.

**Route styles.** Each style is the same Valhalla call with different costing options:

| Style | Valhalla motorcycle options | Note |
| --- | --- | --- |
| Fastest | Defaults | Default for commutes |
| Fun | `use_curvature` high, `use_highways` low, `use_trails` 0 (stay off unpaved roads) | `use_curvature` is marked beta and India's road-surface tags are patchy; field-test that Fun routes avoid broken roads |
| Simple | `use_highways` high, extra cost per turn (`maneuver_penalty` raised) | Main roads, fewer turns, fewer narrow lanes |

**Offline trip pack.** Every planned route is downloaded before the ride:

1. **Corridor:** the route line plus 3 km on each side (10 km at the start and end and around towns), at zoom levels 5 to 15. Zoom 15 shows lanes and turns clearly enough to ride by; closer zooms reuse zoom 15 data. Fun and Simple alternatives are added if the rider asks.
2. **Size:** about 0.1 to 0.2 MB per km of route. A 30 km commute is about 5 MB, and Manali to Leh (about 480 km) is about 60 to 100 MB. These are estimates until we measure real packs.
3. **Limits:** OpenFreeMap allows 3,000 tiles or 50 MB per download, so long routes are split into numbered parts that download one after another (Manali to Leh is about 2 to 3 parts). The app shows a single progress bar and resumes after a dropped connection.
4. **Saved with it:** the route, every maneuver for the next-turn banner, the ETA, and (from M2b) fuel pumps, rest stops (see Key algorithms > Rest stops), hospitals, police and mechanics within 2 km of the route.
5. **Off the route with no signal:** the map still shows the area around the corridor, the planned line stays visible, and the app points back to the nearest point on the route. It can't work out a new route without a signal until routing runs on the phone (Valhalla can do this; planned with voice navigation in M5).
6. **Storage:** packs stay until the rider deletes them, or for 30 days after the ride if they choose auto-clean. Settings shows each pack and its size, and the app warns before a download if less than 500 MB would be left free.
7. **Group rides:** the leader's shared route comes with the same pack, and each member's phone downloads it when they join (M4).

**Group map (M3).** Riders are drawn as a GeoJSON layer on the same map: a coloured dot with name and heading, faded with "last seen" after 60 seconds. The leader's shared route is a second layer. Both update every 5 to 10 seconds from the Realtime Database without redrawing the map.

**Attribution.** The map shows "© OpenStreetMap contributors" and the tile provider credit (MapLibre adds it), plus the search and routing provider credit where their terms ask.

**Data rights of each provider.** Because rider data may later feed paid insights, every provider is checked for what we may keep:

| Provider | Data licence | Can we store results and use them in insights? |
| --- | --- | --- |
| OpenStreetMap data (via OpenFreeMap, Geoapify, Valhalla, Photon) | ODbL | Yes. Single geocoding results are "insubstantial" and can sit beside our data. If we systematically collect OSM places across a city or more into one database, that database must be shared under ODbL; reports drawn from it only need "© OpenStreetMap contributors" credit. |
| Geoapify, Stadia | Service terms plus ODbL | Yes for OSM-derived results; their terms add attribution and plan limits only |
| Ola Maps | Proprietary terms | No for the insights pipeline: its terms bar mixing Ola content with other datasets and using it to build products beyond the app. Display-only use is fine. |
| Google Maps | Proprietary terms | No: storing and caching results is restricted. Hand-off only. |

Our riders' own GPS tracks, stops and ratings are our data (with their consent), not the providers'. Stop locations are stored as our own coordinates; place names are matched against OSM.

**Costs.** Free tiers cover testing and a few hundred riders. Past that: a hosted plan ($20 to $59 a month) or one self-hosted server for Valhalla and Photon covering India (estimated $20 to $40 a month).

## Key algorithms

All thresholds below are starting defaults, to be tuned in field tests.

**Group gap alerts**

1. Each rider's position is converted to progress along the road: distance along the leader's shared route, or along the leader's recorded track if there is no route. Straight-line distance is not used, because hairpins put riders close on the map but far apart on the road.
2. Riders with no update for 60 seconds are left out and shown as "last seen".
3. Sort riders by progress. Front gap = 1st rider minus 2nd rider. Back gap = 2nd-last rider minus last rider. With only two riders, there is one gap.
4. An alert fires when a gap stays above its limit for 30 seconds (default 1 km front, 1.5 km back) and clears when it drops below 80% of the limit, so it doesn't flicker.
5. Every member's phone runs the same calculation on the same data, so everyone gets the alert without extra server work.
6. Each rider can snooze for 10 minutes or mute for the ride. The leader sets the limits for the room.

**Stop detection**

- A stop starts when speed stays under 3 km/h for 2 minutes and the bike stays within 30 m of one spot. It ends when the bike moves more than 50 m away.
- Traffic signals and jams are told apart by movement. In a jam the bike creeps forward every so often and drifts more than 30 m within a few minutes, so that time is logged as "traffic time", its own stat, not as a stop. Halts under 2 minutes, like signals, also count as traffic time. Riders can relabel any stop or traffic period after the ride.
- Stops within 50 m of each other merge. The place name comes from reverse geocoding when online.

**Heat watchdog**

The watchdog uses two signals and acts on whichever is worse. Android's thermal status is the main one, because each phone maker calibrates it for their own hardware ([Android thermal levels](https://source.android.com/docs/core/power/thermal-mitigation)). Battery temperature is the backup, with limits taken from the JEITA charging standard most phones follow: normal charging between 20 and 45°C, slowed charging from 45 to 50°C, charging stopped above 50°C, and some devices shutting down above 55°C ([example spec](https://docs.zebra.com/content/tcm/us/en/mobile-computers/handheld/tc5-series/tc53e-qsg/charging-the-device.html)).

| Level | Android thermal status | Battery temperature | What the app does |
| --- | --- | --- | --- |
| Normal | None or Light | Under 40°C | Nothing |
| Warm | Moderate (Android says apps should cut power now) | 40 to 45°C | Lower brightness, GPS and map updates less often, pause animations |
| Hot | Severe | 45 to 50°C | All of the above, plus an on-screen and spoken warning to unplug the charger and shade the phone |
| Critical | Critical or worse | Over 50°C | Keep only ride recording and group location running, minimum brightness, urgent warning to stop and let it cool. The phone may shut down soon. |

An app can't stop charging on an unrooted phone, so the Hot and Critical warnings ask the rider to unplug. The 40°C line is our own choice to act early; the others come from the standard. Each level clears only after the reading drops 2°C below it, so it doesn't flicker.

**Crash detection**

1. **Armed:** only while a ride is recording and GPS speed has been above 15 km/h for the last 10 seconds. Walking, parking and dropping the phone at home never trigger it.
2. **Impact:** the accelerometer magnitude (all three axes combined) goes above about 4 g for at least 50 ms, read at 50 to 100 samples per second. A single pothole spike is shorter and smaller.
3. **Sudden stop:** within 5 seconds of the impact, GPS speed falls below 5 km/h. A bump at speed doesn't stop the bike, so this filters most false impacts.
4. **Stillness or a fall:** for the next 10 seconds the phone barely moves, or the gyroscope shows it ended up on its side or upside down. A rider who brakes hard and rides on fails this check.
5. **Countdown:** a loud alarm and a full-screen 30-second countdown with a huge Cancel button. Voice "I'm OK" cancels too, if the helmet mic is connected.
6. **Alert:** with no cancel, text every emergency contact the location and a map link through the phone's SMS, repeat the location every 5 minutes for 30 minutes, show the emergency screen, and in a group ride also push the alert to the group. A later "I'm OK" sends a follow-up text.

The 4 g, 50 ms and timing values are starting points. Field tests (testing layer 7) tune them using sensor logs recorded on rough roads. The app says clearly that crash detection is best-effort.

**Fuel range**

1. Each bike profile has tank size and reserve. Fuel economy starts at a typical value for the bike type (for example 35 km/l for a 150 to 200 cc motorcycle) and is replaced by the rider's own average from full-tank fills in the fuel log, once there are 2 or more.
2. After a fill, fuel left = litres filled plus what was left; it drops by distance ridden divided by economy. Riders can correct it with a quick "tank is about half" tap.
3. Range = fuel left × economy × 0.9 (a 10% safety margin for hills, traffic and a heavy load).
4. On a route, pumps within 500 m of the line are taken from OpenStreetMap (`amenity=fuel`), saved with the route for offline use.
5. Warn when the next pump beyond the nearest one is out of range: "Next pump after Tandi is 340 km away; range about 210 km. Fill up at Tandi (12 km)." Warn again at 50 km of range left, and show the nearest pump at all times on the fuel tile.
6. **Fuel button pick.** Pumps ahead along the route within a detour budget (default 2 km or 5 minutes extra, whichever is smaller), ranked by added time, not straight-line distance. Pumps behind the rider are never picked. With no route, the nearest pump ahead in the direction of travel, by road. The tile turns amber below 50 km of range and red when the next pump is beyond range.
7. OSM pump coverage on remote routes is checked before we promise this warning there; the app shows "pump data may be incomplete" where pumps are sparse.

**Rest stops**

OpenStreetMap has no restaurant size or ratings, and Google's ratings can't be stored or reused under its terms. So rest stops are picked in two stages.

*Stage 1, from OpenStreetMap (M2b).* Candidates within 2 km of the route: highway service areas and rest areas (`highway=services`, `highway=rest_area`), restaurants, food courts and fast food (`amenity=restaurant`, `food_court`, `fast_food`), fuel stations, and public toilets (`amenity=toilets`). Each gets a score:

| Signal | Points |
| --- | --- |
| Highway service area or food plaza | +3 |
| Tagged `toilets=yes`, or a public toilet within 100 m | +3 |
| Toilet open to everyone (`toilets:access=yes`), or wheelchair-accessible toilet | +1 |
| A known chain or brand (`brand` tag), which usually means a larger place with standard washrooms | +2 |
| Building footprint over 300 m² or its own car park (a sign of a larger place) | +1 |
| Opening hours known and open at the expected arrival time | +1, or dropped if known closed |
| Tagged `toilets=no` | dropped |

The pack keeps all fuel pumps and the best one or two rest stops in every 30 to 40 km stretch, so there is always a "next decent stop" ahead. Where nothing scores well, the app says "no confirmed washroom for the next 60 km" instead of guessing.

*Food + WC button (M2b).* Offers only stops with a washroom that is confirmed (rider ratings, `toilets=yes` or a public toilet within 100 m) or likely (service area, a known brand, or a large building), within a 5 minute detour, ranked by score and then by added time. Where nothing qualifies, the tile says "No confirmed WC for 60 km" and offers the nearest pump with toilets instead.

*Stage 2, rider ratings (M3).* After a stop of 10 minutes or more, the app asks one optional question card: "Washroom: clean, OK, bad, none", with two quick ticks for "women-friendly" and "safe bike parking". Ratings need a backend, so they start with Firebase in M3. A stop shows a "clean washroom" or "women-friendly" badge only after at least 3 different riders agree in the last 6 months, and ratings never show who gave them. Ratings outrank the OpenStreetMap score once a stop has them. This is also the start of the community stop ratings and, with separate consent, the restaurant insights.

**Home-safe check-in timer**

1. Optional and off until the rider adds at least one contact and turns it on in Settings. Once on, it starts when a ride starts with a destination; the rider can choose "always for solo rides with a destination" or "ask each ride", and skip it for any single ride from the Start screen.
2. Deadline = start + route ETA + buffer (30 minutes by default). Long stops push the deadline back by their length, so a lunch break doesn't trigger it.
3. Ending the ride within 300 m of the destination, or tapping "I'm safe", stops it. The rider can extend by 15, 30 or 60 minutes from the dashboard.
4. At the deadline: a loud alarm and a full-screen "Are you OK?" for 2 minutes. No answer: SMS to the chosen contacts with the last known location and time. If the phone is off or dead, nothing can be sent, so the app tells riders this at setup; the family live link (M3) adds a server-side check for that case.
5. In a group ride, the same timer feeds the end-of-ride roll call.

## Security and privacy

RideDeck's most sensitive asset is a rider's **live location**, followed by their ride history (which shows where they live, work and stop). The main threats are not hackers breaking Firebase, but ordinary misuse: a stranger getting into a group ride through a shared code, someone using the app to follow a person, a leaked API key running up a bill, and personal data handled in a way the DPDP Act doesn't allow. This section ranks those risks and sets the fixes each milestone must ship with. The repository is public, so no key, service account file or secret may ever be committed.

**Assets and who might go after them**

| Asset | Why it matters | Likely attacker |
| --- | --- | --- |
| Live location of each rider in a room | Real-time position of a person, often a woman riding alone to or from a group ride | Stalker, ex-partner, someone who saw the join code on WhatsApp or Reddit |
| Ride history, stops, saved places | Reveals home, work, routine | Stalker, thief who takes the handlebar phone |
| Room codes and join links | Gate to everyone's live location | Anyone who sees the code; bots guessing codes |
| Map, search, routing and AI keys | Paid quotas and bills | Anyone who unpacks the APK |
| Firebase project and remote config | Controls every phone's provider URLs and data | Account takeover of the developer |
| Insights data | Re-identification of riders | Buyer of insights, insider |

**Risks ranked by severity**

Severity combines how likely the risk is and how much harm it does to a rider. Rows 19 and 20 came with the safety kit and family link and keep their numbers. "Ships in" is the milestone that can't pass its gate without the fix.

| # | Severity | Risk | Fix | Ships in |
| --- | --- | --- | --- | --- |
| 1 | Critical | **A stranger joins a group ride and watches everyone live.** Join codes and QR codes get forwarded, posted in WhatsApp groups and screenshotted. Anyone with the code joins anonymously and sees every rider's position. | Joining is a request, not an entry: a new rider shows as "waiting" until the leader (or a co-leader) taps Accept. Riders the leader invited by link from the room screen are accepted automatically only while the link is valid. Every member sees "X joined" and the member list with join time. The leader can remove a rider, which also bans that account from the room. The code stops working once the ride starts unless the leader reopens it, and the leader can make a new code at any time. | M3 |
| 2 | Critical | **Database rules that look right but aren't.** "Only members can read the room" is meaningless if a phone can add itself as a member, or if rooms can be listed or searched by code. | Membership is written only by a Cloud Function that checks the code, the rate limit and the leader's approval. Phones can never write `members`. Room lookup by code happens only inside that function; phones can't list or query rooms. Membership is mirrored into the Realtime Database, because its rules can't read Firestore. Rules are tested in the Firebase emulator in layer 3 (see sketch below), including "non-member can't read", "member can't write another rider", and "removed rider loses access at once". | M3 |
| 3 | Critical | **Live location keeps flowing, or lingers, after the rider thinks it stopped.** A rider ends their ride but the room is still open; their last point (often their home) sits in the database until the room closes 12 hours later. | Sharing stops the moment a rider ends their own ride, leaves the room or swipes the app away, and their live location node is deleted then, not when the room closes. While sharing, a persistent notification and an on-screen "Sharing live" badge are always visible. Sharing has a hard cap of 12 hours per room. **Privacy zones:** within 500 m of the rider's saved Home and Work, the group sees "near home" instead of a position, and no live point is written. The server keeps only the latest point per rider, never a track. | M3 |
| 4 | High | **The app becomes a tracking tool.** An abusive partner or parent creates a "room", joins the victim's phone to it, and watches them. | No silent sharing, ever: joining needs the rider to act on their own phone, the notification can't be hidden, and sharing can't run without an active ride. No "always share with" or family-locator feature. Leaving is one tap and needs no one's permission. The Play listing and in-app notice say location is shared only during group rides. | M3 |
| 5 | High | **Children's data and the DPDP Act.** The Act treats anyone under 18 as a child, needs verifiable parental consent before processing a child's data, and bars tracking and behavioural monitoring of children. 16 and 17-year-olds can legally ride gearless scooters under 50 cc, and pillions can be any age. The current design only blocks under-18s from insights sharing, but group live location and cloud backup are processing too. | Ask for date of birth (or an "I am 18 or older" check) before group rides, cloud backup, AI analysis or insights. Under 18: solo dashboard, map and on-phone recording only, which never leave the phone. No group rides, no backup, no SOS through our servers, until we decide whether verifiable parental consent is worth building. A lawyer confirms this before M3. | M3 |
| 6 | High | **API keys in the app get copied.** Anything in the APK or in Firebase Remote Config can be read by anyone with the app: Remote Config is not a secret store. A copied Geoapify, Stadia, Ola or AI key can drain free quotas (breaking search for every rider) or run up a bill on a paid plan. | Bring a small proxy forward to M1b instead of waiting for M3: search and routing go through one Cloud Function (or similar) that holds the keys, checks Firebase App Check, rate-limits per install, and caches results. The phone holds no provider key. OpenFreeMap tiles need no key. Each provider account gets a hard daily cap (not only a budget alert), separate keys for development and production, and keys are rotated if one ever lands in a commit or log. Google Maps stays a hand-off with no key. Secret scanning and push protection stay on for the repository. | M1b |
| 7 | High | **Fake riders and spoofed positions.** With anonymous sign-in, a new identity is free, so rate limits per account do nothing. A mock-location app can place a "rider" anywhere, trigger fake gap alerts or a fake SOS, or two people can use the same display name to impersonate a friend. | Firebase App Check with Play Integrity is enforced on the Realtime Database, Firestore and Cloud Functions from day one, so only the real app on a real phone can connect. Join rate limits are per install (App Check token) and per room, not per account: 5 wrong codes lock that install out for 15 minutes; a room locks after 20 failed tries in an hour. Each rider gets a unique colour and a short tag (for example "Rahul · 4F") so duplicates stand out; riders signed in with Google show a tick. A rider with mock location on is shown to the group with a warning and doesn't count for gap alerts. SOS and regroup pushes are limited to one every 2 minutes per rider. | M3 |
| 8 | High | **Leadership taken over by the wrong person.** Leadership passes to the earliest-joined online rider after 5 minutes, which could be a stranger or someone who joined early to wait. | Leadership passes only to a co-leader the leader picked. With no co-leader, the room keeps running without a leader (alerts still work) and no one can approve joins until the leader returns. | M3 |
| 9 | Medium | **Search and routing calls leak location to third parties.** Every suggestion request sends the rider's position, and routes reveal start and end points to Geoapify, Stadia or Ola. Under the DPDP Act these providers are our processors. | The proxy strips every identifier (no rider ID, install ID or IP forwarded), rounds the location bias to about 1 km, and doesn't log full queries beyond 7 days. Providers are named in the privacy notice. A data processing agreement or equivalent terms are checked for each paid provider before launch. | M1b |
| 10 | Medium | **Missing DPDP basics.** Notice, consent, a way to reach us, erasure and breach handling must work from day one, also for guests with no account. | One clear notice at first launch (English and Hindi) listing each purpose: group live location, cloud backup, AI analysis, insights. Each has its own switch, and saying no to one changes nothing else. A contact for privacy questions (a grievance contact) in Settings and on the Play listing. "Delete my data" in Settings works for anonymous riders too: it calls a Cloud Function that deletes their user, membership, backup and consent-linked records, and resets the anonymous ID. Retention: live points deleted when sharing stops; room and member records 30 days after the room closes; AI inputs not stored after the answer; backups until the rider deletes them. A breach runbook: who decides, what riders are told, report to the Data Protection Board within 72 hours. Emergency contacts are other people's personal data, so we store only name and number, only for SOS, and the rider is told so. | M3 |
| 11 | Medium | **Insights could still identify a rider.** On a quiet rural stretch, 20 riders over a month can still be "the group that rides every Sunday from X", and cutting a fixed 500 m from each end leaves homes on long rural lanes visible. | Cut a random 500 to 1,000 m from each end, plus any point within 1 km of the rider's saved places. Report time bands of at least 2 hours and periods of at least a month. Keep the 20-rider minimum and also require 50 or more stops per cell. Never include speeds. Run a re-identification check (try to find one known test rider in the output) before the first sale. | Insights |
| 12 | Medium | **The handlebar phone is stolen or lost.** A spare phone on the bars often has no screen lock and holds every ride, saved Home and Work and the home phone number. Android's own backup also copies app data to Google Drive by default. | Ask for a screen lock at first run when the phone has none, and offer an app PIN for history and saved places. Turn off Android auto-backup of the database and preferences (`allowBackup="false"` or data-extraction rules); the app's own backup is the only one. A signed-in rider can sign out other devices, which also stops their live sharing there. | M2 |
| 13 | Medium | **Phone permissions wider than needed.** Background location brings a slower Play review and scares riders; notification access looks like "this app reads my messages". | Avoid `ACCESS_BACKGROUND_LOCATION` entirely: record with a foreground service of type `location` (`FOREGROUND_SERVICE_LOCATION` on Android 14+), started while the app is on screen. After the app is killed or the phone reboots, show "Tap to resume your ride" instead of restarting location in the background, which Android blocks without background permission. Notification access stays only for media controls: the listener stays empty (as today) and the permission screen says so. QR scanning uses Google's code scanner, so no camera permission. Microphone only when voice "I'm OK" or voice rooms are switched on. `SEND_SMS` is asked only when a rider turns on crash SOS or the check-in timer, and declared under Google Play's exception for physical safety and emergency alerts; if it is refused, the app opens a pre-filled SMS for the rider to send. No contacts or call-log permissions: emergency contacts are typed in or picked once with Android's contact picker; "Call home" uses the dialler. `POST_NOTIFICATIONS` is asked when a ride first starts. | M2 |
| 14 | Medium | **Fake or tampered app builds.** Release builds are signed with the debug key today, and testers from Reddit may install APKs passed around in chats. | A real upload key kept off the repository, and Google Play App Signing. Testers install only from Play internal or closed testing, never sideloaded APKs. CI never publishes release builds as public artifacts. | Before the beta |
| 15 | Medium | **Developer account takeover.** Whoever controls the Firebase console or Remote Config can point every phone's search traffic (with rider positions) at their own server. | Two-factor sign-in on the Google, Firebase, Play and provider accounts. Provider URLs from Remote Config must match an allow-list built into the app. Separate Firebase projects for development, staging (load tests) and production. No service account keys in the repo or on laptops; Cloud Functions use their built-in identity. | M1b |
| 16 | Low | **Abuse through text spoken into helmets.** Display names and messages are read aloud. | Quick messages stay fixed presets, no free text. Display names are limited to 20 characters, filtered for slurs, and the leader can rename or remove a rider. | M4 |
| 17 | Low | **AI analysis costs and data.** The AI proxy could be called in a loop, and ride data goes to the AI provider. | App Check and a per-rider daily limit on the proxy. Send only ride stats and stop times, never names, IDs or the first and last kilometre of a track. | M5 |
| 18 | Low | **Join links hijacked by another app.** | Join links are verified Android App Links on our own https domain, carrying a short-lived signed token rather than the room ID. | M3 |
| 19 | High | **Family live link used to follow a rider.** A web link that shows position without an app can be forwarded or left open. | The rider creates the link for one ride only; it carries a long random token, stops showing a position the moment the ride ends (and after 12 hours at most), and the rider can revoke it in one tap. Privacy zones apply. The page shows a "shared by Rahul for this ride" note, isn't indexed by search engines, and never shows history. | M3 |
| 20 | Medium | **False or abused SOS texts.** A false crash alarm scares a family; a prank SOS wastes help. | 30-second countdown before any crash text; manual SOS needs a 3-second hold; the follow-up "I'm OK" text is one tap; SOS texts limited to one burst every 10 minutes. | M2b |

**Realtime Database rules sketch** (live locations; members are mirrored here by the join function, which writes through the admin SDK and so bypasses these rules)

```json
{
  "rules": {
    "members": {
      "$room": {
        ".read": "auth != null && data.child(auth.uid).exists()",
        ".write": false
      }
    },
    "live": {
      "$room": {
        ".read": "auth != null && root.child('members').child($room).child(auth.uid).exists()",
        "$uid": {
          ".write": "auth != null && auth.uid === $uid && root.child('members').child($room).child($uid).exists()",
          ".validate": "newData.hasChildren(['lat', 'lng', 't']) && newData.child('lat').isNumber() && newData.child('lat').val() >= -90 && newData.child('lat').val() <= 90 && newData.child('lng').isNumber() && newData.child('lng').val() >= -180 && newData.child('lng').val() <= 180 && newData.child('t').val() === now"
        }
      }
    }
  }
}
```

There is no rule at the top level, so nothing can be listed. `t` must be the server timestamp, so a phone can't send old or future times. Deleting your own node is always allowed while you are a member; when the function removes a member it also deletes their node. Firestore rules follow the same idea: `users/{uid}` and `backups/{uid}` only for that rider, rooms readable only by members, and no client queries on the `code` field.

**Security tests** (added to the testing layers)

| Layer | Test |
| --- | --- |
| 1. Unit | Privacy zone hides points near Home and Work; insights trimming; age gate blocks group features under 18; SOS rate limit |
| 3. Simulated group | Emulator rule tests: non-member read denied, writing another rider's node denied, removed rider loses access, room listing denied, stale timestamp rejected; join brute force locks out after 5 tries |
| 4. Bench | No location is sent after ride end or app swipe (checked in network logs); APK contains no provider keys (`strings` scan in CI) |
| 8. Closed beta | One tester tries to join a room from a forwarded code without approval, and to follow a rider after they end their ride |

## Backend and data model

Firebase backs only the group, sync, family link and AI features. Everything solo, including the safety kit, is stored on the phone in SQLite and works offline.

**History backup:** ride history backs up automatically over Wi-Fi or tethering, to the rider's choice of our backend (Firestore and Cloud Storage) or their own Google Drive (a private app folder only the app can see). It restores on a new phone. Drive backup costs us nothing to store; backend backup needs Google sign-in.

| Backend piece | Used for | Milestone |
| --- | --- | --- |
| Firebase Auth | Anonymous ID for every rider; optional Google sign-in for backup | M3 |
| Firestore | Users, rooms, members, shared routes, ride history backup | M3 |
| Realtime Database | Live locations, updated every 5 to 10 seconds per rider | M3 |
| Cloud Functions | Search and routing proxy (from M1b), join approvals, room clean-up, family link, AI proxy, SOS fan-out | M1b, M3, M4 |
| Hosting | Family live link page | M3 |
| Cloud Messaging | Invites, SOS, regroup and quick-message pushes | M3 |
| AI model API (via Cloud Functions) | Ride analysis, so the API key never ships in the app | M5 |
| Voice server (LiveKit or similar) | Group voice rooms | M6 |

Cloud Functions need Firebase's pay-as-you-go plan, which still includes a free monthly allowance. A small group of riders should stay inside it.

**Main records**

| Record | Where | Key fields |
| --- | --- | --- |
| Ride | Phone (SQLite), optional cloud copy | id, start/end time, distance, moving time, avg/max speed, elevation gain, destination |
| Track point | Phone | ride id, time, lat, lng, speed, altitude, accuracy |
| Saved place | Phone | id, label (Home, Work, custom), name, lat, lng, last used |
| Planned route | Phone, Firestore when shared | id, from, to, via points, profile, encoded line, maneuvers, distance, duration |
| Stop | Phone | ride id, lat, lng, start time, duration, place name |
| Rest stop | Phone (in the trip pack) | OSM id, name, type, lat, lng, washroom status, score, distance along route |
| Stop rating | Firestore (M3) | OSM id or place key, rater (hidden from other riders), washroom (clean, OK, bad, none), women-friendly, safe parking, time |
| Fuel log | Phone | date, odometer, litres, cost, full tank (yes or no) |
| Bike | Phone | id, name, type (motorcycle, scooter), tank litres, reserve litres, learned km per litre |
| Emergency contact | Phone only | name, phone number, receives (SOS, check-in, both) |
| Medical ID | Phone only | blood group, allergies, conditions, shown on the lock-screen emergency screen if the rider allows |
| Check-in | Phone | ride id, destination, deadline, status (running, safe, alerted) |
| Family link | Firestore | token, rider, ride, created, ends, revoked |
| Consent | Phone and Firestore | user, purpose (app, insights), granted or withdrawn, notice version, time |
| Insight cell | Insights project (separate) | segment or area, time band, rider count, stop count, average stop length; only cells with 20+ riders |
| User | Firestore | id, display name, bike, emergency contacts |
| Room | Firestore | code, leader, created, status, alert distances, shared route (planned route id) |
| Member | Firestore, mirrored to Realtime Database for rules | room, user, join time, status (waiting, accepted, removed), role (leader, co-leader, rider), snooze or mute state |
| Live location | Realtime Database | room, user, lat, lng, speed, heading, server time; latest point only, deleted when the rider stops sharing |

Each rider's live location is deleted when they stop sharing, and anything left is deleted when the room closes. Rooms close automatically 12 hours after the last activity, and room and member records are deleted 30 days later.

## Scale and capacity

Targets: **100** riders at once by the closed beta, **1,000** at once within a year (a busy Sunday morning), and a design that reaches **10,000** by adding servers, not rewriting.

**Assumptions** (to be replaced by real numbers from analytics after the beta):

| Input | Value |
| --- | --- |
| Riders in a group ride at the Sunday peak | 60% of riders online; average group 8, maximum 30 |
| Live location update | Every 5 s while moving, every 30 s while stopped; about 250 bytes on the wire |
| Searches | 2 per ride, about 7 requests each after debounce (6 suggestions, 1 place lookup) |
| Routes | 1 per navigated ride plus about 2 re-routes; a group ride fetches the route once, on the leader's phone |
| Peak start | All riders start within 15 minutes (6 AM Sunday) |
| Track recording | 1 GPS point a second, about 100 bytes in SQLite |

**Load at each size** (riders online at the same time):

| | 100 | 1,000 | 10,000 |
| --- | --- | --- | --- |
| Live location writes (Realtime Database) | 12 a second | 120 a second | 1,200 a second: above the 1,000 a second guideline for one database, so rooms are spread over 2 to 4 database instances by room ID |
| Live location messages delivered | 84 a second | 840 a second, about 0.75 GB an hour | 8,400 a second, about 7.5 GB an hour |
| Open connections | 60 | 600 | 6,000 (limit is 200,000 per database) |
| Search requests at the 6 AM peak | 1 a second | 8 a second | 80 a second |
| Search requests a day (daily riders = online peak) | 1,400 | 14,000 | 140,000 |
| Route requests at the peak | 0.1 a second | 1 a second | 10 a second |
| Map tiles (OpenFreeMap, cached on phone) | about 3 MB per rider-hour | same | same |

**What each size needs:**

| Size | Search and routing | Live data | Rough monthly cost |
| --- | --- | --- | --- |
| 100 | Geoapify free (3,000 a day, 5 a second) | Firebase Blaze plan (Spark caps at 100 connections, too tight) within free allowances | About ₹0 |
| 1,000 | Free tiers run out (14,000 searches a day, 8 a second peak). Self-host Photon and Valhalla for India on one 16 GB server, behind a small cache | One Realtime Database; about 10 to 20 GB downloaded a month | About $25 to $50 (server plus a few GB of Firebase download) |
| 10,000 | Two servers behind a load balancer, or a paid hosted plan | 2 to 4 database instances, rooms assigned by ID | About $200 to $400 |

**Ways to keep load down:** send a live update only when the rider moved 10 m or turned since the last one; slow updates to every 30 s at stops and every 15 s on low battery; cache search results per area on the server; never call search or routing from more than one phone per group for the shared route; keep a 100 MB tile cache on the phone.

**Phone budgets on the realme 6 Pro:** map at 30 frames a second or better while following; battery drain under 15% an hour with screen, GPS and map on; cold start under 2 s; a 3-hour ride stores about 1 MB of track. Tracks older than 90 days are thinned to one point every 5 s.

**Load testing (testing layer 3b):** before M3 ships, a script plays 1,000 fake riders in 125 rooms into a staging Firebase project for 30 minutes; the 95th-percentile delay from one rider's phone to the others' maps must stay under 2 s. Search and routing servers are tested at 3 times the expected peak.

## Keeping rides and groups separate

**Rides on one phone.**

- Every ride gets a random ID (UUID) created on the phone when it starts, so it works offline and never clashes with another phone's rides. Every track point, stop and upload carries it.
- A phone records one ride at a time. The recorder is a state machine (idle, recording, paused, ended); starting a ride while one is open asks to end the old one first.
- If Android kills the app or the phone reboots, the foreground service restarts and continues the open ride if its last point is under 15 minutes old; otherwise it closes the ride at the last point.
- Uploads are sent in numbered chunks per ride, so a retry after a dropped connection never duplicates points.

**Group rooms.**

- A room has a long random ID that can't be guessed, plus a 6-character join code (no look-alike characters such as 0 and O) that works only while the room is open. A join is a request the leader approves. Join attempts are rate-limited per install and per room (see Security and privacy).
- Database security rules let only room members read the room, and let each rider write only their own live location. Only a Cloud Function can add members. Two groups riding the same road share nothing.
- A rider is in one room at a time; joining another room leaves the first. Their own ride recording keeps its ID whether they join or leave mid-ride, and the room keeps a reference to it for the replay.
- Rooms hold at most 30 riders.
- If the leader is offline for 5 minutes, leadership passes to a co-leader the leader picked; with none, the room runs without a leader and no new joins are approved until the leader returns. The leader can also hand it over.
- Each live update carries a server timestamp; an update older than the one already shown is ignored, so late packets can't move a rider backwards.
- One account on two phones: the latest phone takes over the rider's dot, and the other shows "riding on another device".
- Each room stores the app's protocol version; a phone too old to understand the room is asked to update before joining.

## Corner cases

| Situation | What the app does |
| --- | --- |
| GPS lost in a tunnel or ghat section | Freezes the dot and shows "GPS weak". On return, the gap is added as a straight line only if the implied speed is believable (under 150 km/h); otherwise it is left as a gap. |
| GPS jumps in a city (bad reflections) | Drops points with accuracy worse than 50 m or an implied speed over 200 km/h |
| Mobile data or tether drops | Map, saved route and next-turn banner keep working. Group riders show "last seen". Uploads queue. Search falls back to saved and recent places and dropping a pin on the map. |
| Android battery manager kills the app | Foreground service with notification, first-run guide for realme and similar phones, and resume rule above |
| Battery under 15% | GPS every 2 s, live updates every 15 s, lower brightness. Under 5%: save and end the ride. |
| Phone storage nearly full | Warns at 500 MB free; under 100 MB keeps stats but stops storing track points |
| Ride passes midnight or lasts days | Belongs to its start date; durations use the phone's monotonic clock and GPS time, not the wall clock |
| Mock-location app on | Ride is flagged; it doesn't count for gap alerts or insights |
| Leader changes the route mid-ride | Route has a version number; members get "Route updated" and the new line |
| Pillion with the app in the same group | Can mark themselves as pillion, so the bike isn't counted twice in gap alerts |
| Search finds nothing, or spelling is Hinglish | Shows saved and recent places and lets the rider long-press the map to drop a pin |
| A map, search or routing provider is down | Remote config switches provider; cached tiles and the saved route keep working; the Google Maps button stays available |
| App update while a ride is open | Play update is deferred until the ride ends |
| No signal when an SOS or check-in text is due | Android queues the SMS and sends it as soon as any network appears; the alarm and emergency screen keep running. The rider is told at setup that SMS needs some mobile signal. |
| Phone thrown or broken in a crash | The phone stays on the handlebar in most falls, which is where detection works best; if it is destroyed, nothing can be sent, so riders are told the kit is best-effort |
| Bike dropped on its stand or the phone falls off | Crash detection needs speed above 15 km/h just before the impact, so a parked fall doesn't count; a phone falling off at speed triggers the countdown, which the rider cancels |
| Rider forgets to end the ride at home | The check-in alarm asks "Are you OK?" for 2 minutes before any text, and ending within 300 m of the destination counts as safe |
| No pump data on a remote stretch | Fuel tile says "pump data may be incomplete" instead of a confident warning |

## Rider data and insights

This is a future step: the first priority is an app riders adopt without Google Maps. The long-term business is convenience for riders, paid for by insights sold to restaurant, dhaba and hotel owners on riding routes. This section sets the rules now so the data collected from M2 onward can be used later without rework. It is a design, not legal advice: a lawyer reviews it before the first sale.

**Law.** India's Digital Personal Data Protection Act 2023 and its Rules (notified 14 Nov 2025) apply. Most duties (notice, consent, security, erasure, breach reporting) apply from about **13 May 2027**, 18 months after notification, and the app should meet them from day one. GPS tracks and stops are personal data: they show where someone lives, works and eats.

**Consent.**

- Two separate choices, never bundled. Using the app (dashboard, recording, group rides) needs only consent for those features. **Sharing for insights** is a second, optional switch, off by default, with its own plain-language notice in English and Hindi saying what is shared, with whom, and in what form. Saying no changes nothing else in the app.
- The rider can turn insights sharing off in Settings as easily as on. Data not yet aggregated is then removed from the insights pipeline.
- Riders under 18 can't turn on insights sharing (verifiable parental consent is not worth building for this).
- Each consent is stored with the notice version and time, so we can prove it.

**What is shared, and what never is.**

- Never sold or shared: raw tracks, individual stops, names, phone numbers, device IDs, group membership, or anything about one rider.
- Before aggregation: the first and last 500 m of each ride are cut, so homes and offices drop out; rides are stripped of rider ID and given a random ID that changes per ride.
- Insights are counts and averages per road segment or area and time band, for example "riders who stopped within 2 km of this highway stretch on Sunday mornings, average stop 25 minutes, most common time 7 to 9 AM". A cell is reported only if at least 20 different riders contributed in that period, so no one can be singled out.
- Restaurant and hotel owners get reports or a dashboard, never a data download.

**Security and rights.** Insights data lives in a separate project from live group data, with access logged and logs kept for at least a year. A breach is reported to riders and the Data Protection Board as the Rules require (Board report within 72 hours). Riders can see and delete their data from Settings; deleting the account removes it from everything not yet aggregated. Data is kept only while it serves the stated purpose.

**Phasing.** M2 stores stops and the consent record locally. The insights switch and upload arrive after the Reddit check-in, when there is a real buyer to test with.

## Adoption and monitoring

The in-app map is only worth it if riders use it instead of Google Maps. These numbers are tracked from M1b, without location data in analytics:

| Measure | Target after the beta |
| --- | --- |
| Navigated rides that stay on our map (not the Google Maps button) | 70% or more |
| Searches where a suggestion is picked within 2 tries | 85% or more |
| Riders still riding with the app after 7 and 30 days | 40% and 25% |
| Rides per active rider per week | 3 or more |
| Group rides a week, and riders per group | Tracked, no target yet |
| Crash-free sessions | 99.5% or more |

Monitoring: Crashlytics for crashes, Firebase Performance for start time and frame rate, error rates per map provider, and budget alerts on Firebase and the map providers at $10 and $50 a month. Every provider and feature has a remote-config switch to turn it off without an app update.

## Milestones

| Milestone | Scope | Gate |
| --- | --- | --- |
| M1 · Dashboard (done) | Glove tiles, speed and gauge, Google Maps hand-off, music controls, rain lock, themes, heat watchdog | Unit and bench tests pass; a week of your own commutes |
| M1b · In-app map | Map screen and map tile, search with suggestions, saved places, Fastest, Fun and Simple routes, riding with route line and next-turn banner, ask before rerouting, offline trip pack downloaded before every planned ride, Google Maps as optional button, search and routing proxy with App Check and no keys in the app | Unit tests for search debounce and off-route logic; 10 real trips where the next-turn banner is correct at every turn; one 100 km+ ride in flight mode after downloading its trip pack shows the map and every turn |
| M2 · Ride capture | Recording, stats, stop detection, replay, unlimited history, destination mode, GPX export, fuel log, bike profile, service reminders, parking spot | 10 rides, distance within 3% of the bike's odometer |
| M2b · Solo safety and range kit | Check-in timer, crash detection and SOS by SMS, manual SOS, emergency screen and medical ID, fuel range and next-pump warning, break reminders, trip pack places (pumps, hospitals, mechanics) | Crash tests (layer 7) pass; 10 check-in rides with no false texts; fuel range within 10% over 5 fills. **Reddit check-in after this milestone.** |
| M3 · Backend and group rooms | Firebase, anonymous and Google sign-in, backup, age check, rooms with leader approval, live group map, last seen, family live link | Simulated 10-rider group runs without errors; 1,000-rider load test passes (layer 3b); security rule tests and the join-approval test pass |
| M4 · Group tools | Gap alerts, snooze and mute, shared route and trip pack, quick messages, regroup pin, roll call, pack fuel view, crash and SOS alerts to the group | Field tests with 3, then 8 to 10 riders pass |
| M5 · Planning and AI | Weather along the route, AI ride analysis and planning, voice turn-by-turn and rerouting, shareable ride card | 12+ testers for 14 days in closed beta |
| M6 · Voice (optional) | Group voice room, Spotify Jam shortcut | Go or no-go after the beta |
| Later | Loop generator, lean angle stats, community routes and ratings, insights, iPhone version | Decided after the beta |

Each milestone ends with a usable app and a gate from the testing phases below. The Reddit check-in comes after M2b, when there are real ride stats, the safety kit and screenshots to show: the solo pitch is what sets RideDeck apart. Dates get set once M1b is underway and the pace is known.

## Testing phases

Every milestone passes these layers in order. Nothing goes on a real road until the simulated tests pass.

| Layer | What is tested | How | Pass bar |
| --- | --- | --- | --- |
| 1. Unit tests | Gap alerts, stop detection, stats, crash detection, heat levels, search debounce, off-route detection, maneuver to banner text | Automated tests on recorded and made-up data | All pass on every change |
| 2. Simulated rides | Ride recording, stats, destination mode, route following and off-route | Replay saved GPX tracks through Android's mock location | Distance within 1% of the track's length |
| 3. Simulated group | Rooms, live map, gap alerts, snooze | A script plays 5 to 10 fake riders into the Firebase emulator | Alerts fire and clear at the right moments |
| 3b. Load test | Realtime Database, search and routing servers at scale | 1,000 fake riders in 125 rooms for 30 minutes; servers at 3 times peak | 95th-percentile live update delay under 2 s; no errors |
| 4. Bench device tests | Battery drain, heat, background survival | realme 6 Pro plus one other Android phone, screen on for 2 hours, charging and not | App survives 2 hours in the background; heat watchdog steps in |
| 5. Solo field tests | Dashboard, rain lock, recording, stops, route styles, fuel range | About 10 real commutes and one long ride | Distance within 3% of the bike's odometer; no missed stops |
| 5b. Glance and glove tests | Riding screen in sun, at night and in rain | Riders read the screen at arm's length; every control used with winter riding gloves on a wet phone | Next turn and speed read in under 1 second; no missed or wrong taps |
| 6. Group field tests | Live map, gap alerts, quick messages | 3 riders first, then 8 to 10, with planned gaps | Everyone gets each alert; no alert storms |
| 7. Crash detection and safety kit | False triggers and real triggers; check-in and SOS texts | Pothole and rough-road rides; phone dropped onto a cushion at speed-like readings. Never staged crashes. | No false triggers in 10 rides; every drop test triggers; SOS and check-in texts arrive with a correct map link, also after a no-signal stretch |
| 8. Closed beta | Everything, by real riders | Your riding group, 12 or more testers for 14 days | No crash or data-loss bugs open |

The closed beta also meets Google Play's testing rule for new developer accounts if you decide to publish later.

## Risks and open questions

| Risk | Impact | Mitigation |
| --- | --- | --- |
| realme and other Android skins kill background apps | Rides stop recording, group location freezes | Foreground service with a notification; first-run guide to turn off battery optimisation; tested in layer 4 |
| Google Play restricts the SMS permission | Crash and check-in texts can't be sent without a tap | Declare `SEND_SMS` under Play's physical safety and emergency alerts exception and apply before the beta; fallback is a pre-filled SMS plus the group push |
| False crash alarms (potholes, phone falling off) | Families scared, riders turn the feature off | Speed, impact, sudden-stop and stillness checks, 30-second countdown, tuned in layer 7 |
| Crash detection isn't unique (CoRoute offers it free) | Weak pitch | Position the combination: dashboard, map, safety and fuel range in one app that stays on screen |
| OSM pump and hospital data thin in rural India | Fuel warning or emergency screen wrong | Check Manali–Leh, Spiti and Western Ghats before promising it; "data may be incomplete" label |
| Fun routes send bikes onto broken roads | Bad experience, danger | `use_trails` 0, field-test Fun routes, riders can report a bad road |
| Weather API licence | Open-Meteo's free tier is non-commercial | Paid plan once on the Play Store |
| Asteride and others already own group tracking | Group features alone won't win riders | Solo-first positioning; group built on the solo kit |
| Background location needs Play review | Slower approval if publishing | Avoid it: foreground service of type `location` started from the app, and "Tap to resume" after a restart (see Security and privacy) |
| Map or AI keys copied from the app | Quotas drained, bills | No keys in the app; search, routing and AI through a proxy with App Check from M1b; hard daily caps per provider |
| Under-18 riders and pillions | DPDP Act breach (parental consent, no tracking of children) | Age check before group rides, backup and AI; under-18 use stays on the phone |
| No live traffic in open routing | Slower ETAs and worse routes in city traffic | Optional "Open in Google Maps" button; revisit Ola Maps or traffic-aware hosted plans later |
| Indian addresses are thin in OpenStreetMap | Search misses house numbers, shops and new buildings | Test Ola Maps against Geoapify on 50 real searches from the riding group before M1b ships; providers are swappable |
| Free map services change terms or go down | Search, routes or tiles stop working | Provider URLs in remote config; cached tiles and saved routes keep working; self-hosting path documented |
| Map rendering heats the phone | Heat watchdog trips sooner | Lower frame rate and fewer label updates at Warm; map follows the watchdog levels |
| Bluetooth tether and helmet headset share the radio | Dropouts or audio glitches | Test both together in layer 5; Wi-Fi hotspot as fallback |
| Heat and an old battery on the spare phone | Shutdowns, swelling | Heat watchdog, sun visor, battery checks |
| Live location is sensitive; a stranger or abuser follows a rider | Stalking, real harm, loss of trust | Leader approves every join, sharing stops and is deleted at ride end, privacy zones around Home and Work, App Check, rules tested in the emulator (see Security and privacy) |
| Selling insights breaks rider trust or the DPDP Act | Fines, riders leave | Separate opt-in, never raw data, 20-rider minimum per cell, lawyer review before the first sale |
| A provider's terms forbid storing its results | Insights built on data we can't use | Only OSM-based providers feed stored data; Ola and Google stay display-only |

**Open questions**

- [x] Final app name.
- [x] SOS route. Decided: SMS from the rider's own phone (works without data or our backend), plus a group push in group rides.
- [ ] Is Geoapify's Indian address search good enough? Test on 50 real searches before M1b ships; Ola Maps is the display-only fallback.
- [ ] What insights would a restaurant or hotel owner actually pay for? Ask a few on the group's usual routes after the Reddit check-in.
- [ ] When to build voice turn-by-turn: after M1b field tests, by evaluating Ferrostar against our own guidance.
- [ ] Default gap limits: are 1 km front and 1.5 km back right for your group?
- [ ] Can someone join a group ride without an account, as a guest? Decided: yes, using an anonymous ID and a display name.
- [ ] Under-18 riders: keep them to solo, on-phone features, or build verifiable parental consent? Recommended: solo only; a lawyer confirms before M3.
- [ ] Which AI model and how much analysis per ride is free? Decided on the model: the cheapest small model (for example Claude Haiku 5.5), with the choice kept behind the backend so it can change without an app update. Free allowance and pricing are deferred until after the Reddit check-in.

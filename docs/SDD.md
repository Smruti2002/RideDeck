# Bike dashboard app: software design document

Dec 14, 2026 · @Smruti · revised Dec 19, 2026: map, search and routing built into the app; security and privacy section added

## Overview

Working name: **RideDeck** (placeholder). An Android app that turns a handlebar-mounted phone into a glove-friendly riding dashboard, records every ride, and lets a group of riders see each other live with gap alerts. It runs on a spare phone or the rider's main phone. Internet comes from Bluetooth tethering to the rider's main phone, or the phone's own data.

**Goals**

- A dashboard usable with gloves at a glance: speed, navigation, music, time, battery.
- A map built into the app: search with suggestions, a two-wheeler route on our own map, and riding with that route on screen, so riders don't leave the dashboard. The same map shows group riders later.
- Solo ride capture: distance, speeds, stops and a map replay, with a destination mode for trips like a sunrise point.
- Group ride mode: live map of all members, the same map on every rider's phone for the whole ride, with too-far-ahead and too-far-behind alerts that riders can snooze.
- Safety: crash detection, SOS and a heat watchdog.
- AI ride analysis and next-ride planning (food and fuel stops).
- Android first, built so an iPhone version doesn't need a rewrite.
- Later business: with each rider's separate opt-in consent, turn ride and stop patterns into aggregated, anonymised insights for restaurants, dhabas and hotels on riding routes (see Rider data and insights).

**Non-goals for now**

- Auto-start on bike power (dropped, since many riders will use their main phone).
- Live traffic. No open routing service has it, so an optional "Open in Google Maps" button stays for traffic-heavy trips.
- Voice turn-by-turn with automatic rerouting in the first map milestone. It follows in a later phase (see Maps, search and routing).
- Our own map engine or map data. We use MapLibre, OpenStreetMap data and hosted services.
- Our own music streaming or synced music. Group listening uses Spotify Jam.
- Play Store launch and monetisation. These wait until the idea is tested with riders on Reddit.

## Users and key scenarios

| Rider | Scenario | What the app does |
| --- | --- | --- |
| Daily commuter | City ride to work | Dashboard with speed, picks a saved place, two-wheeler route on the in-app map, music tile, ride logged in the background |
| Solo weekend rider | Early ride to a sunrise point | Destination mode: ETA vs sunrise, countdown, stops detected, summary on arrival |
| Group ride leader | Sunday ride with 8 friends | Creates a room, shares a QR code, plans the route on the in-app map and shares it, sees everyone live on the same map, gets gap alerts |
| Group member | Joins from their normal phone | Scans the code, appears on the map, gets alerts and quick messages, can snooze alerts |
| Any rider | After a ride | Ride summary, map replay, optional AI analysis and suggestions for next time |
| Any rider | Crash or breakdown | Crash detection or SOS sends location to an emergency contact and to the group |

## Features by phase

Each phase ships something usable on its own. Solo features never depend on the backend.

**Phase 1: Dashboard (offline, no backend)**

- Home screen of huge glove-sized tiles: speed, clock, battery, navigation, music, call home, nearest fuel.
- GPS speedometer and trip meter.
- Navigation hand-off to Google Maps (two-wheeler mode) with a destination picked in the app. Travel mode is a toggle on the dashboard: two-wheeler by default, switchable to car, so the app also works as a car dashboard. (Shipped in M1; replaced by Phase 1b as the main route, kept as an optional button.)
- Music controls for any player (Spotify, YT Music, local files) through Android's media session.
- Rain lock: ignores wet-screen touches, volume buttons still work.
- Day and night themes, keep-screen-on while riding.
- Heat watchdog (see Key algorithms).

**Phase 1b: In-app map, search and route (no backend of our own)**

- Map screen built into the app (MapLibre, OpenStreetMap vector tiles), day and night styles matching the dashboard, rider's position and heading, follow mode that keeps the bike centred and the road ahead visible.
- Search box with suggestions as you type, biased to the rider's location. Recent searches, saved places (Home, Work, favourite spots) and "nearest fuel" come from the same search service.
- Route preview: tap a suggestion or long-press the map to get a two-wheeler route (car when the travel toggle says so), distance and ETA, with up to two alternatives.
- Riding with the route: the route line stays on the map, with a big next-turn banner (arrow, distance, street name) and remaining distance and ETA. When the rider leaves the route by more than 50 m for 10 seconds, the app asks for a new route.
- A map tile on the dashboard shows a small live map with the next turn; tap opens the full map.
- "Open in Google Maps" stays as a secondary button for live traffic.
- Offline: the visible area and the current route corridor are cached; the rider can download their city or a trip area ahead of time. Saved places and recent searches work offline; search and new routes need a connection.

**Phase 2: Ride capture (no backend)**

- Start, pause and end a ride. Background recording with a foreground service.
- Per ride: distance, moving and stopped time, average and moving-average speed, max speed, elevation gain.
- Automatic stop detection with place, time and duration.
- Map replay of the route with stops marked, on the same in-app map. Ride history list.
- Destination mode: ETA, sunrise or sunset countdown, arrival summary.
- GPX export. Automatic history backup to our backend or Google Drive. Fuel and mileage log, service reminders, saved parking spot.

**Phase 3: Group rides (needs backend)**

- No sign-up to ride: each phone gets an invisible anonymous ID plus a display name, so guests can join group rides. Google sign-in is optional, only for cloud backup.
- Create a room, join by code, QR or link. Leader role.
- Every member sees the same live map of the whole group at all times, not only the leader, "last seen" for anyone offline. Riders are a layer on the Phase 1b map, so the route and the group show together.
- Gap alerts with configurable distance, snooze for 10 minutes or mute for the ride.
- Leader plans the route on the in-app map and shares it, so everyone rides the same line with the same next-turn banner. Gap alerts measure progress along this route.
- Quick messages ("fuel stop", "need a break", "regroup here") read aloud, regroup pin.
- Location sharing ends automatically when the ride ends.

**Phase 4: Safety and AI**

- Crash detection with a 30-second cancel countdown, then a push alert with location to the group. SMS to emergency contacts comes later.
- Manual SOS button.
- AI ride analysis: summary of the ride, patterns across rides, suggested food and fuel stops for a planned route.
- Voice turn-by-turn and automatic rerouting through the helmet headset (Ferrostar or our own guidance on Valhalla's instructions), once the Phase 1b route view has proven itself on real rides.
- Rain-on-route weather alerts.

**Phase 5: Voice (optional, later)**

- Group voice room over the internet, heard through each rider's helmet Bluetooth.
- Group music through Spotify Jam, launched from the app, not built in.

**Later: iPhone version** once the Android app is stable.

## Architecture and tech stack

_(Architecture diagram is in the original Claude Doc. In short: Flutter app with Kotlin plugins on the handlebar phone; music players on the same phone; map tiles, search and routing services and the Firebase backend reached over the main phone's Bluetooth tether.)_

The app draws its own map and talks to music players on the same phone. Over the tether it fetches map tiles, search suggestions and routes from hosted services, and reaches Firebase for group features. Google Maps is only an optional hand-off.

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
| Backend | Firebase | Auth, live data, functions and push in one free-tier service |
| Target device | realme 6 Pro (Android 11) first; minimum Android 10 | Thermal status API needs Android 10 |

## Maps, search and routing

Full comparison and sources: [map-options.md](map-options.md).

**Why this stack.** osmdroid is archived and Android-only. OsmAnd is GPLv3 and its Play Store use needs OsmAnd's written permission. Organic Maps' code is Apache 2.0, but it is a whole C++ app rather than an embeddable map, and its map files have a non-free licence since August 2025. MapLibre is the open map engine both web and mobile apps embed, and its Flutter plugin is published by MapLibre itself.

**One interface, swappable providers.** The app calls a small `MapServices` layer with three parts, each with a provider behind it that can change without touching screens:

| Part | Call | First provider | Fallback or later |
| --- | --- | --- | --- |
| Tiles and style | Style URL | OpenFreeMap | Self-hosted PMTiles on cloud storage |
| Search | `suggest(text, near)`, `place(id)`, `reverse(lat, lng)` | Geoapify | Self-hosted Photon for India; Ola Maps for display only |
| Routing | `route(from, to, via, profile)` | Valhalla on a hosted plan (Geoapify or Stadia) | Self-hosted Valhalla with an India extract |

Provider URLs come from remote config, not the app build, so a provider can be switched or blocked without an app update; the app only accepts URLs on a built-in allow-list. Keys never ship in the app or in remote config (both can be read by anyone with the APK): from M1b, search and routing calls go through a thin proxy that holds the keys, checks App Check, rate-limits and caches popular results (see Security and privacy).

**Search rules.** Suggestions start at 3 characters with a 300 ms pause, at most one request in flight, biased to the rider's location and India. Results are cached for the session. The public Nominatim server is never used for suggestions (its policy forbids it) and only for stop names through our cache at under 1 request a second.

**Route rules.** Two-wheeler routes use Valhalla's `motorcycle` profile (or `motor_scooter` if the rider sets a scooter), car routes use `auto`. The route comes back with maneuvers (turn type, street, distance), which drive the next-turn banner. Off-route is more than 50 m from the line for 10 seconds; the app then fetches a new route, at most once every 30 seconds.

**Offline.** MapLibre caches recently seen tiles. The rider can download an area (city or trip corridor) within OpenFreeMap's limit of 3,000 tiles or 50 MB per download; bigger areas are split into several downloads. A route fetched before losing signal stays on the map and the next-turn banner keeps working, since it only needs GPS and the saved maneuvers.

**Group map (Phase 3).** Riders are drawn as a GeoJSON layer on the same map: a coloured dot with name and heading, faded with "last seen" after 60 seconds. The leader's shared route is a second layer. Both update every 5 to 10 seconds from the Realtime Database without redrawing the map.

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

Severity combines how likely the risk is and how much harm it does to a rider. "Ships in" is the milestone that can't pass its gate without the fix.

| # | Severity | Risk | Fix | Ships in |
| --- | --- | --- | --- | --- |
| 1 | Critical | **A stranger joins a group ride and watches everyone live.** Join codes and QR codes get forwarded, posted in WhatsApp groups and screenshotted. Anyone with the code joins anonymously and sees every rider's position. | Joining is a request, not an entry: a new rider shows as "waiting" until the leader (or a co-leader) taps Accept. Riders the leader invited by link from the room screen are accepted automatically only while the link is valid. Every member sees "X joined" and the member list with join time. The leader can remove a rider, which also bans that account from the room. The code stops working once the ride starts unless the leader reopens it, and the leader can make a new code at any time. | M3 |
| 2 | Critical | **Database rules that look right but aren't.** "Only members can read the room" is meaningless if a phone can add itself as a member, or if rooms can be listed or searched by code. | Membership is written only by a Cloud Function that checks the code, the rate limit and the leader's approval. Phones can never write `members`. Room lookup by code happens only inside that function; phones can't list or query rooms. Membership is mirrored into the Realtime Database, because its rules can't read Firestore. Rules are tested in the Firebase emulator in layer 3 (see sketch below), including "non-member can't read", "member can't write another rider", and "removed rider loses access at once". | M3 |
| 3 | Critical | **Live location keeps flowing, or lingers, after the rider thinks it stopped.** A rider ends their ride but the room is still open; their last point (often their home) sits in the database until the room closes 12 hours later. | Sharing stops the moment a rider ends their own ride, leaves the room or swipes the app away, and their live location node is deleted then, not when the room closes. While sharing, a persistent notification and an on-screen "Sharing live" badge are always visible. Sharing has a hard cap of 12 hours per room. **Privacy zones:** within 500 m of the rider's saved Home and Work, the group sees "near home" instead of a position, and no live point is written. The server keeps only the latest point per rider, never a track. | M3 |
| 4 | High | **The app becomes a tracking tool.** An abusive partner or parent creates a "room", joins the victim's phone to it, and watches them. | No silent sharing, ever: joining needs the rider to act on their own phone, the notification can't be hidden, and sharing can't run without an active ride. No "always share with" or family-locator feature. Leaving is one tap and needs no one's permission. The Play listing and in-app notice say location is shared only during group rides. | M3 |
| 5 | High | **Children's data and the DPDP Act.** The Act treats anyone under 18 as a child, needs verifiable parental consent before processing a child's data, and bars tracking and behavioural monitoring of children. 16 and 17-year-olds can legally ride gearless scooters under 50 cc, and pillions can be any age. The current design only blocks under-18s from insights sharing, but group live location and cloud backup are processing too. | Ask for date of birth (or an "I am 18 or older" check) before group rides, cloud backup, AI analysis or insights. Under 18: solo dashboard, map and on-phone recording only, which never leave the phone. No group rides, no backup, no SOS through our servers, until we decide whether verifiable parental consent is worth building. A lawyer confirms this before M3. | M3 |
| 6 | High | **API keys in the app get copied.** Anything in the APK or in Firebase Remote Config can be read by anyone with the app: Remote Config is not a secret store. A copied Geoapify, Stadia, Ola or AI key can drain free quotas (breaking search for every rider) or run up a bill on a paid plan. | Bring a small proxy forward to M1b instead of waiting for Phase 3: search and routing go through one Cloud Function (or similar) that holds the keys, checks Firebase App Check, rate-limits per install, and caches results. The phone holds no provider key. OpenFreeMap tiles need no key. Each provider account gets a hard daily cap (not only a budget alert), separate keys for development and production, and keys are rotated if one ever lands in a commit or log. Google Maps stays a hand-off with no key. Secret scanning and push protection stay on for the repository. | M1b |
| 7 | High | **Fake riders and spoofed positions.** With anonymous sign-in, a new identity is free, so rate limits per account do nothing. A mock-location app can place a "rider" anywhere, trigger fake gap alerts or a fake SOS, or two people can use the same display name to impersonate a friend. | Firebase App Check with Play Integrity is enforced on the Realtime Database, Firestore and Cloud Functions from day one, so only the real app on a real phone can connect. Join rate limits are per install (App Check token) and per room, not per account: 5 wrong codes lock that install out for 15 minutes; a room locks after 20 failed tries in an hour. Each rider gets a unique colour and a short tag (for example "Rahul · 4F") so duplicates stand out; riders signed in with Google show a tick. A rider with mock location on is shown to the group with a warning and doesn't count for gap alerts. SOS and regroup pushes are limited to one every 2 minutes per rider. | M3 |
| 8 | High | **Leadership taken over by the wrong person.** Leadership passes to the earliest-joined online rider after 5 minutes, which could be a stranger or someone who joined early to wait. | Leadership passes only to a co-leader the leader picked. With no co-leader, the room keeps running without a leader (alerts still work) and no one can approve joins until the leader returns. | M3 |
| 9 | Medium | **Search and routing calls leak location to third parties.** Every suggestion request sends the rider's position, and routes reveal start and end points to Geoapify, Stadia or Ola. Under the DPDP Act these providers are our processors. | The proxy strips every identifier (no rider ID, install ID or IP forwarded), rounds the location bias to about 1 km, and doesn't log full queries beyond 7 days. Providers are named in the privacy notice. A data processing agreement or equivalent terms are checked for each paid provider before launch. | M1b |
| 10 | Medium | **Missing DPDP basics.** Notice, consent, a way to reach us, erasure and breach handling must work from day one, also for guests with no account. | One clear notice at first launch (English and Hindi) listing each purpose: group live location, cloud backup, AI analysis, insights. Each has its own switch, and saying no to one changes nothing else. A contact for privacy questions (a grievance contact) in Settings and on the Play listing. "Delete my data" in Settings works for anonymous riders too: it calls a Cloud Function that deletes their user, membership, backup and consent-linked records, and resets the anonymous ID. Retention: live points deleted when sharing stops; room and member records 30 days after the room closes; AI inputs not stored after the answer; backups until the rider deletes them. A breach runbook: who decides, what riders are told, report to the Data Protection Board within 72 hours. Emergency contacts are other people's personal data, so we store only name and number, only for SOS, and the rider is told so. | M3 |
| 11 | Medium | **Insights could still identify a rider.** On a quiet rural stretch, 20 riders over a month can still be "the group that rides every Sunday from X", and cutting a fixed 500 m from each end leaves homes on long rural lanes visible. | Cut a random 500 to 1,000 m from each end, plus any point within 1 km of the rider's saved places. Report time bands of at least 2 hours and periods of at least a month. Keep the 20-rider minimum and also require 50 or more stops per cell. Never include speeds. Run a re-identification check (try to find one known test rider in the output) before the first sale. | Insights |
| 12 | Medium | **The handlebar phone is stolen or lost.** A spare phone on the bars often has no screen lock and holds every ride, saved Home and Work and the home phone number. Android's own backup also copies app data to Google Drive by default. | Ask for a screen lock at first run when the phone has none, and offer an app PIN for history and saved places. Turn off Android auto-backup of the database and preferences (`allowBackup="false"` or data-extraction rules); the app's own backup is the only one. A signed-in rider can sign out other devices, which also stops their live sharing there. | M2 |
| 13 | Medium | **Phone permissions wider than needed.** Background location brings a slower Play review and scares riders; notification access looks like "this app reads my messages". | Avoid `ACCESS_BACKGROUND_LOCATION` entirely: record with a foreground service of type `location` (`FOREGROUND_SERVICE_LOCATION` on Android 14+), started while the app is on screen. After the app is killed or the phone reboots, show "Tap to resume your ride" instead of restarting location in the background, which Android blocks without background permission. Notification access stays only for media controls: the listener stays empty (as today) and the permission screen says so. QR scanning uses Google's code scanner, so no camera permission. Microphone only when voice "I'm OK" or voice rooms are switched on. No SMS, contacts or call-log permissions; "Call home" uses the dialler. `POST_NOTIFICATIONS` is asked when a ride first starts. | M2 |
| 14 | Medium | **Fake or tampered app builds.** Release builds are signed with the debug key today, and testers from Reddit may install APKs passed around in chats. | A real upload key kept off the repository, and Google Play App Signing. Testers install only from Play internal or closed testing, never sideloaded APKs. CI never publishes release builds as public artifacts. | Before the beta |
| 15 | Medium | **Developer account takeover.** Whoever controls the Firebase console or Remote Config can point every phone's search traffic (with rider positions) at their own server. | Two-factor sign-in on the Google, Firebase, Play and provider accounts. Provider URLs from Remote Config must match an allow-list built into the app. Separate Firebase projects for development, staging (load tests) and production. No service account keys in the repo or on laptops; Cloud Functions use their built-in identity. | M1b |
| 16 | Low | **Abuse through text spoken into helmets.** Display names and messages are read aloud. | Quick messages stay fixed presets, no free text. Display names are limited to 20 characters, filtered for slurs, and the leader can rename or remove a rider. | M4 |
| 17 | Low | **AI analysis costs and data.** The AI proxy could be called in a loop, and ride data goes to the AI provider. | App Check and a per-rider daily limit on the proxy. Send only ride stats and stop times, never names, IDs or the first and last kilometre of a track. | M5 |
| 18 | Low | **Join links hijacked by another app.** | Join links are verified Android App Links on our own https domain, carrying a short-lived signed token rather than the room ID. | M3 |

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
| 1. Unit | Privacy zone hides points near Home and Work; insights trimming; age gate blocks group features under 18 |
| 3. Simulated group | Emulator rule tests: non-member read denied, writing another rider's node denied, removed rider loses access, room listing denied, stale timestamp rejected; join brute force locks out after 5 tries |
| 4. Bench | No location is sent after ride end or app swipe (checked in network logs); APK contains no provider keys (`strings` scan in CI) |
| 8. Closed beta | One tester tries to join a room from a forwarded code without approval, and to follow a rider after they end their ride |

## Backend and data model

Firebase backs only the group, sync and AI features. Everything solo is stored on the phone in SQLite and works offline.

**History backup:** ride history backs up automatically over Wi-Fi or tethering, to the rider's choice of our backend (Firestore and Cloud Storage) or their own Google Drive (a private app folder only the app can see). It restores on a new phone. Drive backup costs us nothing to store; backend backup needs Google sign-in.

| Backend piece | Used for | Phase |
| --- | --- | --- |
| Firebase Auth | Anonymous ID for every rider; optional Google sign-in for backup | 3 |
| Firestore | Users, rooms, members, shared routes, ride history backup | 3 |
| Realtime Database | Live locations, updated every 5 to 10 seconds per rider | 3 |
| Cloud Functions | Join links, room clean-up, AI proxy, SOS fan-out | 3, 4 |
| Cloud Messaging | Invites, SOS, regroup and quick-message pushes | 3 |
| AI model API (via Cloud Functions) | Ride analysis, so the API key never ships in the app | 4 |
| Voice server (LiveKit or similar) | Group voice rooms | 5 |

Cloud Functions need Firebase's pay-as-you-go plan, which still includes a free monthly allowance. A small group of riders should stay inside it.

**Main records**

| Record | Where | Key fields |
| --- | --- | --- |
| Ride | Phone (SQLite), optional cloud copy | id, start/end time, distance, moving time, avg/max speed, elevation gain, destination |
| Track point | Phone | ride id, time, lat, lng, speed, altitude, accuracy |
| Saved place | Phone | id, label (Home, Work, custom), name, lat, lng, last used |
| Planned route | Phone, Firestore when shared | id, from, to, via points, profile, encoded line, maneuvers, distance, duration |
| Stop | Phone | ride id, lat, lng, start time, duration, place name |
| Fuel log | Phone | date, odometer, litres, cost |
| Consent | Phone and Firestore | user, purpose (app, insights), granted or withdrawn, notice version, time |
| Insight cell | Insights project (separate) | segment or area, time band, rider count, stop count, average stop length; only cells with 20+ riders |
| User | Firestore | id, display name, bike, emergency contacts |
| Room | Firestore | code, leader, created, status, alert distances, shared route (planned route id) |
| Member | Firestore, mirrored to Realtime Database for rules | room, user, join time, status (waiting, accepted, removed), role (leader, co-leader, rider), snooze or mute state |
| Live location | Realtime Database | room, user, lat, lng, speed, heading, server time; latest point only, deleted when the rider stops sharing |

Each rider's live location is deleted when they stop sharing, and anything left is deleted when the room closes. Rooms close automatically 12 hours after the last activity, and room and member records are deleted 30 days later.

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
6. **Alert:** with no cancel, send an SOS push with the location and a map link to the group (SMS to emergency contacts is a later addition), then keep sharing live location until cancelled.

The 4 g, 50 ms and timing values are starting points. Field tests (testing layer 7) tune them using sensor logs recorded on rough roads. The app says clearly that crash detection is best-effort.

## Milestones

| Milestone | Scope | Gate |
| --- | --- | --- |
| M1 · Dashboard (done) | Glove tiles, speed, Google Maps hand-off, music controls, rain lock, themes, heat watchdog | Unit and bench tests pass; a week of your own commutes |
| M1b · In-app map | Map screen and dashboard map tile, search with suggestions, saved places, two-wheeler route preview with ETA, riding with route line and next-turn banner, off-route re-fetch, offline area download, Google Maps as optional button, search and routing proxy with App Check and no keys in the app | Unit tests for the search debounce and off-route logic; 10 real trips where the next-turn banner is correct at every turn |
| M2 · Ride capture and stats | Recording, stats, stop detection, replay, destination mode, GPX export, fuel log, service reminders | 10 rides, distance within 3% of the bike's odometer |
| M3 · Backend and group rooms | Firebase setup, sign-in, rooms by code, QR or link, live group map, last seen | Simulated 10-rider group runs without errors; 1,000-rider load test passes (layer 3b); security rule tests and the join-approval test pass |
| M4 · Gap alerts and group tools | Gap alerts, snooze and mute, leader's shared route, quick messages read aloud, regroup pin | Field tests with 3, then 8 to 10 riders pass |
| M5 · Safety and AI | Crash detection, SOS, AI ride analysis and planning, rain-on-route alerts, voice turn-by-turn and rerouting | Crash tests pass; 12+ testers for 14 days in closed beta |
| M6 · Voice (optional) | Group voice room over the internet, Spotify Jam shortcut | Go or no-go after the beta |

Each milestone ends with a usable app and a gate from the testing phases below. The diamonds mark the gates. The Reddit check-in fits after M2, once there are real ride stats and screenshots to show. Dates get set once M1 is underway and the pace is known.

## Testing phases

Every milestone passes these layers in order. Nothing goes on a real road until the simulated tests pass.

| Layer | What is tested | How | Pass bar |
| --- | --- | --- | --- |
| 1. Unit tests | Gap alerts, stop detection, stats, crash detection, heat levels, search debounce, off-route detection, maneuver to banner text | Automated tests on recorded and made-up data | All pass on every change |
| 2. Simulated rides | Ride recording, stats, destination mode, route following and off-route | Replay saved GPX tracks through Android's mock location | Distance within 1% of the track's length |
| 3. Simulated group | Rooms, live map, gap alerts, snooze | A script plays 5 to 10 fake riders into the Firebase emulator | Alerts fire and clear at the right moments |
| 3b. Load test | Realtime Database, search and routing servers at scale | 1,000 fake riders in 125 rooms for 30 minutes; servers at 3 times peak | 95th-percentile live update delay under 2 s; no errors |
| 4. Bench device tests | Battery drain, heat, background survival | realme 6 Pro plus one other Android phone, screen on for 2 hours, charging and not | App survives 2 hours in the background; heat watchdog steps in |
| 5. Solo field tests | Dashboard, rain lock, recording, stops | About 10 real commutes and one long ride | Distance within 3% of the bike's odometer; no missed stops |
| 6. Group field tests | Live map, gap alerts, quick messages | 3 riders first, then 8 to 10, with planned gaps | Everyone gets each alert; no alert storms |
| 7. Crash detection | False triggers and real triggers | Pothole and rough-road rides; phone dropped onto a cushion at speed-like readings. Never staged crashes. | No false triggers in 10 rides; every drop test triggers |
| 8. Closed beta | Everything, by real riders | Your riding group, 12 or more testers for 14 days | No crash or data-loss bugs open |

The closed beta also meets Google Play's testing rule for new developer accounts if you decide to publish later.

## Risks and open questions

| Risk | Impact | Mitigation |
| --- | --- | --- |
| realme and other Android skins kill background apps | Rides stop recording, group location freezes | Foreground service with a notification; first-run guide to turn off battery optimisation; tested in layer 4 |
| Google Play restricts the SMS permission | Crash SMS can't be sent directly from the app | Send SOS through the backend with an SMS provider, or a push to the group first; decide before Phase 4 |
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
- [ ] SOS route: SMS provider through the backend, or group push only at first? Decided: group push only at first.
- [ ] Is Geoapify's Indian address search good enough? Test on 50 real searches before M1b ships; Ola Maps is the display-only fallback.
- [ ] What insights would a restaurant or hotel owner actually pay for? Ask a few on the group's usual routes after the Reddit check-in.
- [ ] When to build voice turn-by-turn: after M1b field tests, by evaluating Ferrostar against our own guidance.
- [ ] Default gap limits: are 1 km front and 1.5 km back right for your group?
- [ ] Can someone join a group ride without an account, as a guest? Decided: yes, using an anonymous ID and a display name.
- [ ] Under-18 riders: keep them to solo, on-phone features, or build verifiable parental consent? Recommended: solo only; a lawyer confirms before M3.
- [ ] Which AI model and how much analysis per ride is free? Decided on the model: the cheapest small model (for example Claude Haiku 5.5), with the choice kept behind the backend so it can change without an app update. Free allowance and pricing are deferred until after the Reddit check-in.

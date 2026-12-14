# Bike dashboard app: software design document

Dec 14, 2026 · @Smruti

## Overview

Working name: **RideDeck** (placeholder). An Android app that turns a handlebar-mounted phone into a glove-friendly riding dashboard, records every ride, and lets a group of riders see each other live with gap alerts. It runs on a spare phone or the rider's main phone. Internet comes from Bluetooth tethering to the rider's main phone, or the phone's own data.

**Goals**

- A dashboard usable with gloves at a glance: speed, navigation, music, time, battery.
- Solo ride capture: distance, speeds, stops and a map replay, with a destination mode for trips like a sunrise point.
- Group ride mode: live map of all members, the same map on every rider's phone for the whole ride, with too-far-ahead and too-far-behind alerts that riders can snooze.
- Safety: crash detection, SOS and a heat watchdog.
- AI ride analysis and next-ride planning (food and fuel stops).
- Android first, built so an iPhone version doesn't need a rewrite.

**Non-goals for now**

- Auto-start on bike power (dropped, since many riders will use their main phone).
- Turn-by-turn navigation built in-house. The app hands off to Google Maps.
- Our own music streaming or synced music. Group listening uses Spotify Jam.
- Play Store launch and monetisation. These wait until the idea is tested with riders on Reddit.

## Users and key scenarios

| Rider | Scenario | What the app does |
| --- | --- | --- |
| Daily commuter | City ride to work | Dashboard with speed, Google Maps two-wheeler route, music tile, ride logged in the background |
| Solo weekend rider | Early ride to a sunrise point | Destination mode: ETA vs sunrise, countdown, stops detected, summary on arrival |
| Group ride leader | Sunday ride with 8 friends | Creates a room, shares a QR code, shares the route, sees everyone live, gets gap alerts |
| Group member | Joins from their normal phone | Scans the code, appears on the map, gets alerts and quick messages, can snooze alerts |
| Any rider | After a ride | Ride summary, map replay, optional AI analysis and suggestions for next time |
| Any rider | Crash or breakdown | Crash detection or SOS sends location to an emergency contact and to the group |

## Features by phase

Each phase ships something usable on its own. Solo features never depend on the backend.

**Phase 1: Dashboard (offline, no backend)**

- Home screen of huge glove-sized tiles: speed, clock, battery, navigation, music, call home, nearest fuel.
- GPS speedometer and trip meter.
- Navigation hand-off to Google Maps (two-wheeler mode) with a destination picked in the app. Travel mode is a toggle on the dashboard: two-wheeler by default, switchable to car, so the app also works as a car dashboard.
- Music controls for any player (Spotify, YT Music, local files) through Android's media session.
- Rain lock: ignores wet-screen touches, volume buttons still work.
- Day and night themes, keep-screen-on while riding.
- Heat watchdog (see Key algorithms).

**Phase 2: Ride capture and stats (offline)**

- Start, pause and end a ride. Background recording with a foreground service.
- Per ride: distance, moving and stopped time, average and moving-average speed, max speed, elevation gain.
- Automatic stop detection with place, time and duration.
- Map replay of the route with stops marked. Ride history list.
- Destination mode: ETA, sunrise or sunset countdown, arrival summary.
- GPX export. Automatic history backup to our backend or Google Drive. Fuel and mileage log, service reminders, saved parking spot.

**Phase 3: Group rides (needs backend)**

- No sign-up to ride: each phone gets an invisible anonymous ID plus a display name, so guests can join group rides. Google sign-in is optional, only for cloud backup.
- Create a room, join by code, QR or link. Leader role.
- Every member sees the same live map of the whole group at all times, not only the leader, "last seen" for anyone offline.
- Gap alerts with configurable distance, snooze for 10 minutes or mute for the ride.
- Leader shares a route so everyone navigates the same way.
- Quick messages ("fuel stop", "need a break", "regroup here") read aloud, regroup pin.
- Location sharing ends automatically when the ride ends.

**Phase 4: Safety and AI**

- Crash detection with a 30-second cancel countdown, then a push alert with location to the group. SMS to emergency contacts comes later.
- Manual SOS button.
- AI ride analysis: summary of the ride, patterns across rides, suggested food and fuel stops for a planned route.
- Rain-on-route weather alerts.

**Phase 5: Voice (optional, later)**

- Group voice room over the internet, heard through each rider's helmet Bluetooth.
- Group music through Spotify Jam, launched from the app, not built in.

**Later: iPhone version** once the Android app is stable.

## Architecture and tech stack

_(Architecture diagram is in the original Claude Doc. In short: Flutter app with Kotlin plugins on the handlebar phone; Google Maps and music players on the same phone; Firebase backend reached through the main phone's Bluetooth tether.)_

The app talks to Google Maps and music players on the same phone, and reaches the backend through the main phone's Bluetooth tether.

| Part | Choice | Why |
| --- | --- | --- |
| App framework | Flutter (Dart) | One codebase for Android now and iPhone later |
| Platform code | Kotlin plugins | Foreground location service, media session, thermal status, sensors |
| Maps in the app | Google Maps SDK for Flutter | Group map, ride replay, stops |
| Turn-by-turn | Google Maps app (hand-off) | Best Indian traffic data and two-wheeler routes, free |
| Local storage | SQLite (drift) | Rides and track points offline |
| Backend | Firebase | Auth, live data, functions and push in one free-tier service |
| Target device | realme 6 Pro (Android 11) first; minimum Android 10 | Thermal status API needs Android 10 |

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
| Stop | Phone | ride id, lat, lng, start time, duration, place name |
| Fuel log | Phone | date, odometer, litres, cost |
| User | Firestore | id, display name, bike, emergency contacts |
| Room | Firestore | code, leader, created, status, alert distances, shared route |
| Member | Firestore | room, user, join time, snooze or mute state |
| Live location | Realtime Database | room, user, lat, lng, speed, heading, time |

Live locations are deleted when a room closes. Rooms close automatically 12 hours after the last activity.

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
| M1 · Dashboard | Glove tiles, speed, Google Maps hand-off, music controls, rain lock, themes, heat watchdog | Unit and bench tests pass; a week of your own commutes |
| M2 · Ride capture and stats | Recording, stats, stop detection, replay, destination mode, GPX export, fuel log, service reminders | 10 rides, distance within 3% of the bike's odometer |
| M3 · Backend and group rooms | Firebase setup, sign-in, rooms by code, QR or link, live group map, last seen | Simulated 10-rider group runs without errors |
| M4 · Gap alerts and group tools | Gap alerts, snooze and mute, leader's shared route, quick messages read aloud, regroup pin | Field tests with 3, then 8 to 10 riders pass |
| M5 · Safety and AI | Crash detection, SOS, AI ride analysis and planning, rain-on-route alerts | Crash tests pass; 12+ testers for 14 days in closed beta |
| M6 · Voice (optional) | Group voice room over the internet, Spotify Jam shortcut | Go or no-go after the beta |

Each milestone ends with a usable app and a gate from the testing phases below. The diamonds mark the gates. The Reddit check-in fits after M2, once there are real ride stats and screenshots to show. Dates get set once M1 is underway and the pace is known.

## Testing phases

Every milestone passes these layers in order. Nothing goes on a real road until the simulated tests pass.

| Layer | What is tested | How | Pass bar |
| --- | --- | --- | --- |
| 1. Unit tests | Gap alerts, stop detection, stats, crash detection, heat levels | Automated tests on recorded and made-up data | All pass on every change |
| 2. Simulated rides | Ride recording, stats, destination mode | Replay saved GPX tracks through Android's mock location | Distance within 1% of the track's length |
| 3. Simulated group | Rooms, live map, gap alerts, snooze | A script plays 5 to 10 fake riders into the Firebase emulator | Alerts fire and clear at the right moments |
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
| Background location needs Play review | Slower approval if publishing | Write the justification and demo video during beta |
| Navigation runs in Google Maps, not inside the dashboard | Rider switches between apps | Large return button, Android split screen, or Google's paid Navigation SDK later |
| Bluetooth tether and helmet headset share the radio | Dropouts or audio glitches | Test both together in layer 5; Wi-Fi hotspot as fallback |
| Heat and an old battery on the spare phone | Shutdowns, swelling | Heat watchdog, sun visor, battery checks |
| Live location is sensitive | Privacy complaints | Sharing only during a ride, auto-deleted when the room closes, clear on-screen indicator |

**Open questions**

- [x] Final app name.
- [ ] SOS route: SMS provider through the backend, or group push only at first? Decided: group push only at first.
- [ ] Default gap limits: are 1 km front and 1.5 km back right for your group?
- [ ] Can someone join a group ride without an account, as a guest? Decided: yes, using an anonymous ID and a display name.
- [ ] Which AI model and how much analysis per ride is free? Decided on the model: the cheapest small model (for example Claude Haiku 5.5), with the choice kept behind the backend so it can change without an app update. Free allowance and pricing are deferred until after the Reddit check-in.

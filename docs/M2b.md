# M2b · Solo safety and range kit: setup and testing

M2b adds what a solo rider needs when something goes wrong, often where there's no data signal: a home-safe check-in timer, crash detection and SOS by SMS, a manual SOS, an emergency screen with a medical ID, fuel range with a next-pump warning, break reminders, and Food + WC stops along the route. Everything works with SMS and the phone alone.

Everything that texts anyone is **off** until the rider adds a contact and turns it on (Settings → **Safety**). Fuel range, the emergency screen and rest stops work with no setup.

## How it works

- **Safety settings** (Settings → Safety): your name for the texts; emergency contacts typed or picked from the phone's contacts (no contacts permission; each gets SOS, check-in or both); the check-in switch, "on every route" or "ask at start", the spare time after arrival (15 to 90 min, default 30) and an optional "I've arrived" text; crash detection; the medical ID; **Send a test text**. Contacts and the medical ID stay on the phone.
- **Texts:** with the SMS permission they go out by themselves; without it RideDeck opens your SMS app with the text ready. Android reports whether each text reached the network. With no signal (or flight mode) a text fails, so RideDeck **tries again every minute for 2 hours** and the emergency screen says "No signal: 1 text waiting… Call 112 if you can". Android itself does not retry.
- **Home-safe check-in:** starting a route ride sets a deadline of arrival time plus the spare time; the riding screen shows **Home by 18:45**. Stops push it back by their length. At the deadline the phone rings and asks **Are you OK?** (**I'm safe**, **+15**, **+30**, **+60 min**). With no answer for 2 minutes, the check-in contacts get your last location. Ending the ride within 300 m of the destination stops it; ending elsewhere asks **Stop the home-safe timer?**. It survives an app restart.
- **Crash detection** (only while a ride is recording and you've been above 15 km/h for 10 s): a hit of at least 4 g for 50 ms, then the bike under 5 km/h within 5 s, then 10 s lying still or tipped over 60°. That starts a **30 second countdown** with a loud alarm (plays on silent) over the lock screen, and a huge **I'm OK · Cancel**. No cancel: your SOS contacts get "may have crashed" with a map link, then your location every 5 minutes for 30 minutes. **I'm OK** stops it and tells them.
- **Manual SOS:** the red **SOS** button on the riding screen, Just ride and the dashboard. A tap opens the emergency screen; **hold for 3 seconds** to text. One SOS burst per 10 minutes.
- **Emergency screen:** Call 112, the nearest hospital, police station and bike mechanic (from the route's saved places, or a search when online), the medical ID for a helper, and what happened to the texts.
- **Fuel range:** fuel left × your km/l (learned from the fuel log) × 0.9. Fuel left starts from the last fill (or **Tank is about Full / ¾ / ½ / ¼ / Reserve**, by holding the dashboard's Fuel tile or in Bike and fuel) and drops with every km recorded. The Fuel tile and button show the range; amber under 50 km, red when the next pump on the route is out of range. On a route, the alert slot says e.g. "Next pump after Tandi is 340 km away; range about 210 km. Fill up at Tandi (12 km)." It is spoken once, and again under 50 km.
- **Places along the route:** saving a trip pack also saves pumps, food, washrooms, hospitals, police and mechanics within 2 km of the route (OpenStreetMap through the proxy's `/corridor` endpoint, Overpass). They work offline.
- **Food + WC button:** the next good stop with a confirmed (**WC ✓**) or likely (**WC ?**) washroom within a 5 minute detour, its distance and the extra time. One tap adds it as a stop; tap again within 6 s to undo. With nothing good ahead it says "No confirmed WC for 60 km" and offers a pump with toilets.
- **Break reminders:** after about 2 hours of riding without a stop, "Time for a break" points to the next good stop (**Stop there** or **Later**, 30 min).

This is a best-effort helper, not an emergency service: texts need mobile signal, and crash detection can miss a crash or raise a false alarm. The settings screen says so.

## Tests

`flutter test` runs everything, including:

| Test file | What it checks |
| --- | --- |
| `test/safety/crash_detector_test.dart` | Impact, stop and stillness is a crash; ending on its side counts; potholes, hard braking and a phone picked up and carried don't; arming only when recording above 15 km/h for 10 s |
| `test/safety/safety_core_test.dart` | Check-in deadline, push-back, extend, arrival radius; SOS texts and schedule; fuel tank and range warnings (the SDD's Tandi example); rest-stop scoring and Food + WC picks; places along a route |
| `test/safety/safety_controller_test.dart` | With a fake clock: check-in ask then text after 2 min, only to check-in contacts, never twice; stops push it back; I'm safe and extend; arrival; restart; no-permission fallback; no-signal retry every minute and give-up after 2 h; crash from accelerometer samples to SOS and 6 updates; cancel; a bump while riding on; sensors off when not needed; manual SOS rate limit and I'm OK; range and break alerts |
| `test/m2b_screens_test.dart` | Settings (pick a contact, switches, test text, saved); crash countdown cancel and run-out; SOS tap vs 3 s hold; check-in chip, ask and I'm safe; "ask at start"; end ride short of the destination; Food + WC adds and undoes the stop; low-fuel alert; dashboard range tile and tank setting; break reminder; every safety view at four phone sizes |
| `functions/src/test/proxy.test.ts` | `/corridor`: Overpass query, kinds, tags kept, area, cache, rate limit |

**Emulator gate** (Android Studio emulator, Google Play image, API 30+):

```sh
tool/emulator_gate.sh m2b
```

Texts go through the emulator's real SMS (its modem accepts any number; nothing leaves the computer). The script saves the sent box to `build/gate/sms_sent.txt`.

1. *Crash, real sensors:* fixes say the bike rides at 50 km/h; the script sets the emulator's accelerometer to a 6 g hit (`adb emu sensor set acceleration`), then to the phone lying on its side, and the bike stops. The countdown must start from the phone's own sensor stream; with no cancel, the SOS text must be reported sent by Android.
2. *Check-in:* a route ride whose deadline passes asks "Are you OK?", and texts after 2 minutes.
3. *Flight mode:* with the trip pack saved, flight mode on: Food + WC shows the plaza with **WC ✓**, the emergency screen shows the hospital from the pack, an SOS reports "No signal", and once flight mode is off the text goes by itself.

## On-phone test (the M2b gate, realme 6 Pro)

Before riding: Settings → Safety, add yourself (or a friend who knows) as the contact, turn on check-in and crash detection, allow SMS, **Send a test text**.

1. **Crash tests (testing layer 7):** with a ride recording, drop the phone on a cushion from hand height, tap it hard on the tank, ride over potholes and speed breakers: none must start the countdown. Then, stopped, with a recording ride: shake hard and lay it flat on its side for 10 s; the countdown must start; cancel it. (Don't crash the bike.)
2. **10 check-in rides with no false texts:** ride to a saved destination with check-in on; arrive and end the ride; no text should go. Once, end the ride short of it, keep the timer, and let it ask; answer **I'm safe**.
3. **Fuel range within 10% over 5 fills:** fill to full, note the range shown; at each of the next 5 fills compare the range the app predicted against the km you actually rode on that tank.
4. **SMS with no data:** turn mobile data off (keep the SIM on) and send a test text: it must arrive.

## Proxy update

The proxy gains `POST /corridor` (places along a route, from OpenStreetMap's Overpass API; no key) and the `police` and `mechanic` nearby categories. Redeploy it with `firebase deploy --only functions`. Deploy asks for `OVERPASS_URL`; the default public server is fine for personal use (its usage policy asks for under 10,000 requests a day). Results are cached for 24 hours and limited to 4 corridor calls a minute per phone.

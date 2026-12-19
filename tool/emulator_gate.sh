#!/usr/bin/env bash
# M1b emulator gate. Runs integration_test/m1b_gate_test.dart on a running
# Android emulator and does what the test asks on "RIDEDECK_GATE:" lines:
# flight mode on/off and screenshots (saved to build/gate/).
#
#   tool/emulator_gate.sh                 # all M1b gate tests
#   tool/emulator_gate.sh m2              # M2 ride capture gate
#   tool/emulator_gate.sh m2b             # M2b safety kit gate
#   tool/emulator_gate.sh -s emulator-5556
#   tool/emulator_gate.sh replay test_data/gpx/fixture_on_route.gpx
#       # plays a GPX file through the emulator's real GPS, one point a
#       # second, for a manual run with --dart-define=FIXTURE_ROUTING=true
#
# Needs: flutter and adb on PATH, an emulator with Google Play (API 30+)
# and internet for the first part of the flight mode test.
set -euo pipefail
cd "$(dirname "$0")/.."

SERIAL=""
if [[ "${1:-}" == "-s" ]]; then SERIAL="$2"; shift 2; fi
if [[ -z "$SERIAL" ]]; then
  SERIAL="$(adb devices | awk '/^emulator-[0-9]+\tdevice/{print $1; exit}')"
fi
if [[ -z "$SERIAL" ]]; then
  echo "No running emulator found. Start one in Android Studio first." >&2
  exit 1
fi
ADB=(adb -s "$SERIAL")

flight() {
  # Android 11+; the older settings/broadcast way is the fallback.
  if ! "${ADB[@]}" shell cmd connectivity airplane-mode "$1" 2>/dev/null; then
    local v=0; [[ "$1" == enable ]] && v=1
    "${ADB[@]}" shell settings put global airplane_mode_on "$v"
    "${ADB[@]}" shell am broadcast -a android.intent.action.AIRPLANE_MODE >/dev/null
  fi
  echo ">> flight mode $1d"
}

PKG=app.ridedeck.ridedeck
REPLAY_PID=""

# Plays a GPX file through the emulator's GPS, one point a second, at
# 30 km/h (16.2 knots, the fixture route's speed).
replay() {
  grep -o 'lat="[^"]*" lon="[^"]*"' "$1" | sed -E 's/lat="([^"]*)" lon="([^"]*)"/\2 \1/' |
    while read -r lng lat; do
      "${ADB[@]}" emu geo fix "$lng" "$lat" 900 8 16.2 >/dev/null
      sleep 1
    done
}

if [[ "${1:-}" == "replay" ]]; then
  gpx="${2:?usage: tool/emulator_gate.sh replay file.gpx}"
  echo ">> playing $gpx on $SERIAL (Ctrl-C to stop)"
  replay "$gpx"
  exit 0
fi

TEST=integration_test/m1b_gate_test.dart
case "${1:-}" in
  m2) TEST=integration_test/m2_gate_test.dart; shift ;;
  m2b) TEST=integration_test/m2b_gate_test.dart; shift ;;
esac

mkdir -p build/gate
cleanup() {
  [[ -n "$REPLAY_PID" ]] && kill "$REPLAY_PID" 2>/dev/null || true
  flight disable || true
  "${ADB[@]}" shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1 || true
}
trap cleanup EXIT
flight disable

flutter test "$TEST" -d "$SERIAL" "$@" 2>&1 |
  while IFS= read -r line; do
    printf '%s\n' "$line"
    case "$line" in
      *"RIDEDECK_GATE: flight-mode on"*) flight enable ;;
      *"RIDEDECK_GATE: flight-mode off"*) flight disable ;;
      *"RIDEDECK_GATE: grant-location"*)
        for p in ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION POST_NOTIFICATIONS SEND_SMS; do
          "${ADB[@]}" shell pm grant "$PKG" "android.permission.$p" 2>/dev/null || true
        done
        echo ">> granted location, notifications and SMS"
        ;;
      *"RIDEDECK_GATE: replay-start "*)
        file="${line##*RIDEDECK_GATE: replay-start }"
        replay "$file" &
        REPLAY_PID=$!
        echo ">> replaying $file through the emulator GPS"
        ;;
      *"RIDEDECK_GATE: accel "*)
        # x y z in m/s² for the emulator's accelerometer.
        read -r ax ay az <<<"${line##*RIDEDECK_GATE: accel }"
        "${ADB[@]}" emu sensor set acceleration "$ax:$ay:$az" >/dev/null
        echo ">> accelerometer $ax:$ay:$az"
        ;;
      *"RIDEDECK_GATE: screen-off"*)
        "${ADB[@]}" shell input keyevent KEYCODE_SLEEP
        echo ">> screen off"
        ;;
      *"RIDEDECK_GATE: screen-on"*)
        "${ADB[@]}" shell input keyevent KEYCODE_WAKEUP
        "${ADB[@]}" shell wm dismiss-keyguard >/dev/null 2>&1 || true
        echo ">> screen on"
        ;;
      *"RIDEDECK_GATE: sms-inbox"*)
        "${ADB[@]}" shell content query --uri content://sms/sent --projection address:body \
          >"build/gate/sms_sent.txt" 2>&1 || true
        echo ">> saved build/gate/sms_sent.txt"
        cat build/gate/sms_sent.txt
        ;;
      *"RIDEDECK_GATE: screenshot "*)
        name="${line##*RIDEDECK_GATE: screenshot }"
        "${ADB[@]}" exec-out screencap -p >"build/gate/${name}.png" &&
          echo ">> saved build/gate/${name}.png"
        ;;
    esac
  done
exit "${PIPESTATUS[0]}"

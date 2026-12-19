#!/usr/bin/env bash
# M1b emulator gate. Runs integration_test/m1b_gate_test.dart on a running
# Android emulator and does what the test asks on "RIDEDECK_GATE:" lines:
# flight mode on/off and screenshots (saved to build/gate/).
#
#   tool/emulator_gate.sh                 # all gate tests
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

if [[ "${1:-}" == "replay" ]]; then
  gpx="${2:?usage: tool/emulator_gate.sh replay file.gpx}"
  echo ">> playing $gpx on $SERIAL (Ctrl-C to stop)"
  grep -o 'lat="[^"]*" lon="[^"]*"' "$gpx" | sed -E 's/lat="([^"]*)" lon="([^"]*)"/\2 \1/' |
    while read -r lng lat; do
      "${ADB[@]}" emu geo fix "$lng" "$lat" >/dev/null
      sleep 1
    done
  exit 0
fi

mkdir -p build/gate
trap 'flight disable || true' EXIT
flight disable

flutter test integration_test/m1b_gate_test.dart -d "$SERIAL" "$@" 2>&1 |
  while IFS= read -r line; do
    printf '%s\n' "$line"
    case "$line" in
      *"RIDEDECK_GATE: flight-mode on"*) flight enable ;;
      *"RIDEDECK_GATE: flight-mode off"*) flight disable ;;
      *"RIDEDECK_GATE: screenshot "*)
        name="${line##*RIDEDECK_GATE: screenshot }"
        "${ADB[@]}" exec-out screencap -p >"build/gate/${name}.png" &&
          echo ">> saved build/gate/${name}.png"
        ;;
    esac
  done
exit "${PIPESTATUS[0]}"

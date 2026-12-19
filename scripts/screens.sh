#!/bin/bash
# Opens every screen of the app with demo data on a simulator and saves a screenshot.
#   scripts/screens.sh <Rashaqa.app> <device name> <out-dir> [screens...]
set -uo pipefail

APP="$1"
DEVICE="$2"
OUT="$3"
shift 3
SCREENS=("$@")
[ ${#SCREENS[@]} -eq 0 ] && SCREENS=(today celebrate awards checkin steps walk walkpause walksetup walkreal walkextras walkkuwait walklog walkreport ramadan ramadansettings proteinnudge food search market kdd savedmeals mealphoto kuwaiti restaurants recipes plan gain shopping workouts workout home homeworkout stretch stretchsession pilates pilatessession records calendar plates alternatives profile goal guide guidegain monthly measuregoals slider cycle bodyfat sleep coach widgets lockwidgets codegen expired lock offline body account reminders photos photogallery backup report assistant onboarding result)
BUNDLE_ID="com.rashaqa.app"
mkdir -p "$OUT"

UDID="$(xcrun simctl list devices available -j | DEVICE="$DEVICE" python3 -c '
import json, os, sys
want = os.environ["DEVICE"]
best = None
for runtime, devs in sorted(json.load(sys.stdin)["devices"].items()):
    if "iOS" not in runtime:
        continue
    for d in devs:
        if d.get("isAvailable") and d["name"] == want:
            best = d["udid"]
print(best or "")
')"
if [ -z "$UDID" ]; then
    echo "No simulator named '$DEVICE'. Available:"
    xcrun simctl list devices available | grep -i iphone | head -20
    exit 0
fi
echo "Screens on $DEVICE ($UDID)"
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 \
    --cellularBars 4 --wifiBars 3 2>/dev/null || true
xcrun simctl install "$UDID" "$APP"

shoot() {
    local screen="$1" name="$2"
    xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE_ID" \
        -demo YES -screen "$screen" -AppleLanguages "(ar)" -AppleLocale ar_KW >/dev/null 2>&1
    sleep 7
    xcrun simctl io "$UDID" screenshot "$OUT/$name.png" >/dev/null 2>&1 && echo "  $name"
}

xcrun simctl ui "$UDID" appearance light 2>/dev/null || true
# The first launch is slower (cold caches); warm it up once.
xcrun simctl launch "$UDID" "$BUNDLE_ID" -demo YES -AppleLanguages "(ar)" >/dev/null 2>&1; sleep 5
for s in "${SCREENS[@]}"; do shoot "$s" "$s"; done
# the walking report's demo PDF, written by the app during the walkreport screen
DATA="$(xcrun simctl get_app_container "$UDID" "$BUNDLE_ID" data 2>/dev/null || true)"
[ -n "$DATA" ] && [ -f "$DATA/Documents/walk-report.pdf" ] && cp "$DATA/Documents/walk-report.pdf" "$OUT/walk-report.pdf"
[ -n "$DATA" ] && [ -f "$DATA/Documents/walk-week.pdf" ] && cp "$DATA/Documents/walk-week.pdf" "$OUT/walk-week.pdf"
[ -n "$DATA" ] && [ -f "$DATA/Documents/walk-month.pdf" ] && cp "$DATA/Documents/walk-month.pdf" "$OUT/walk-month.pdf"

if [ "${DARK:-1}" = "1" ]; then
    xcrun simctl ui "$UDID" appearance dark 2>/dev/null || true
    for s in today workout; do shoot "$s" "dark-$s"; done
    xcrun simctl ui "$UDID" appearance light 2>/dev/null || true
fi

xcrun simctl spawn "$UDID" log show --last 5m --style compact \
    --predicate 'process == "Rashaqa" AND (messageType == error OR messageType == fault)' 2>/dev/null \
    | tail -60 > "$OUT/system.log" || true
xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
xcrun simctl shutdown "$UDID" 2>/dev/null || true
ls -la "$OUT"

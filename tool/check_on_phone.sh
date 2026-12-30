#!/usr/bin/env bash
# Checks the app on a connected phone or emulator. Build the release first.
#
# It uninstalls Doneyard before and after, so do not run it on a phone that
# holds habits you want to keep.
set -euo pipefail
app=app.doneyard
out=build/phone
mkdir -p "$out"

# Taps the thing on screen whose text or description matches $1.
tap() {
  local bounds
  for _ in $(seq 15); do
    adb shell uiautomator dump /sdcard/screen.xml >/dev/null 2>&1 || true
    adb pull -q /sdcard/screen.xml "$out/screen.xml" >/dev/null 2>&1 || true
    bounds=$(python3 - "$out/screen.xml" "$1" <<'PY' || true
import re, sys
import xml.etree.ElementTree as tree
for node in tree.parse(sys.argv[1]).iter("node"):
    words = node.get("content-desc") or node.get("text") or ""
    if re.fullmatch(sys.argv[2], words):
        a, b, c, d = map(int, re.findall(r"\d+", node.get("bounds")))
        print((a + c) // 2, (b + d) // 2)
        break
PY
    )
    if [ -n "$bounds" ]; then
      # shellcheck disable=SC2086
      [ "${2:-tap}" = look ] || adb shell input tap $bounds
      return 0
    fi
    sleep 1
  done
  echo "Not on screen: $1" >&2
  adb exec-out screencap -p >"$out/not-found.png"
  return 1
}
see() { tap "$1" look; }

echo "The app on a real database"
flutter test integration_test
adb uninstall "$app" >/dev/null 2>&1 || true

echo "The release build, from first opening"
adb install build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell am start -W "$app/.MainActivity"
tap "Add a habit"
see "Habit name.*|.*stretch.*" || true
adb shell input text Read
tap "Add habit"

echo "Test 2.4: a tick survives closing the app straight away"
tap "Read, not done"
adb shell am force-stop "$app"
adb shell am start -W "$app/.MainActivity"
see "Read, done"
adb exec-out screencap -p >"$out/ticked.png"

if adb logcat -d | grep -E "FATAL EXCEPTION|E/flutter"; then
  echo "The release build reported an error." >&2
  exit 1
fi
adb uninstall "$app" >/dev/null
echo "All phone checks passed"

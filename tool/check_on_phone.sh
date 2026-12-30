#!/usr/bin/env bash
# Checks a connected phone or emulator: the app on a real database, then the
# release build opening by itself. Build the release first.
set -euo pipefail
mkdir -p build/phone

flutter test integration_test
adb uninstall app.doneyard >/dev/null 2>&1 || true

adb install build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell am start -W app.doneyard/.MainActivity | tee build/phone/start.txt
sleep 5
adb exec-out screencap -p > build/phone/first-open.png
if adb logcat -d | grep -E "FATAL EXCEPTION|E/flutter"; then
  echo "The release build reported an error." >&2
  exit 1
fi

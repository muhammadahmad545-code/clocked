#!/bin/bash
# README screenshots: the demo build (tool/demo_main.dart, made-up apps and usage) on an emulator.
# Usage: screenshots.sh <demo apk>
set -eu
PKG=dev.basalt.apppulse; OUT=screenshots
mkdir -p "$OUT"
adb wait-for-device
adb install -r -g "$1"

# A slow emulator may report that its own launcher is stuck; that pop-up would cover every picture.
adb shell settings put global hide_error_dialogs 1

# Show an evening, on today's date.
adb root >/dev/null; sleep 3; adb wait-for-device
adb shell settings put global auto_time 0
adb shell "date \$(date +%m%d)2040.00" >/dev/null; sleep 2

# A tidy status bar: full battery, no notification icons.
adb shell settings put global sysui_demo_allowed 1
demo() { adb shell am broadcast -a com.android.systemui.demo -e command "$@" >/dev/null; }
clean_bar() {
  demo enter
  demo clock -e hhmm 2040
  demo battery -e level 100 -e plugged false
  demo network -e wifi hide -e mobile hide -e airplane show
  demo notifications -e visible false
}

# snap <file name> <screen>
snap() {
  adb shell am force-stop "$PKG"; sleep 1
  adb shell am start -W -n "$PKG/.MainActivity" --es route "$2" >/dev/null
  sleep 10
  clean_bar; sleep 2
  for i in 1 2 3; do
    adb shell dumpsys window windows | grep -q "Application Not Responding" || break
    [ "$i" = 3 ] && { echo "::error::a system pop-up covers $1"; exit 1; }
    adb shell am force-stop com.google.android.apps.nexuslauncher; sleep 5
  done
  adb exec-out screencap -p > "$OUT/$1.png"
}

snap warm-up today
rm "$OUT/warm-up.png"
for screen in today apps insights limits app focus today-dark insights-dark limits-dark; do
  snap "$screen" "$screen"
done
ls -la "$OUT"

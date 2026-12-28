#!/usr/bin/env bash
# لقطات الساعة من المحاكي: watch_shots.sh <NazmWatch.app> <مجلد> "إصدار|اسم الساعة"...
set -uo pipefail
APP="$1"; OUT="$2"; shift 2; mkdir -p "$OUT"; B=app.kon.nazm.watchkitapp
xcrun() { perl -e 'alarm shift; exec @ARGV' "${LIMIT:-60}" /usr/bin/xcrun "$@" || { local r=$?; [ $r -lt 128 ] || echo "error: stuck $r: ${*:1:3}"; return $r; }; }
for T in "$@"; do
  V="${T%%|*}"; DEV="${T#*|}"; ID=$(xcrun simctl list devices "watchOS $V" available | grep -F "$DEV (" | head -1 | grep -oE '[0-9A-F-]{36}')
  [ -n "$ID" ] || ID=$(xcrun simctl create "$DEV" "$DEV" "com.apple.CoreSimulator.SimRuntime.watchOS-${V/./-}") || { echo "error: no $DEV"; continue; }
  LIMIT=240 xcrun simctl boot "$ID"; LIMIT=360 xcrun simctl bootstatus "$ID" -b >/dev/null; echo "booted $DEV ${SECONDS}s"
  LIMIT=240 xcrun simctl install "$ID" "$APP"; xcrun simctl privacy "$ID" grant location $B; N="${DEV// /}"
  command xcrun simctl spawn "$ID" log stream --predicate 'process == "NazmWatch" AND eventMessage CONTAINS "MISBAH"' > "$OUT/log-$N.txt" 2>&1 & LOG=$!
  shot() { # لغة شاشة
    [ -z "${WONLY:-}" ] || [[ "$1-$2" =~ ^($WONLY)$ ]] || return 0
    ( export SIMCTL_CHILD_MISBAH_SHOT="$2" SIMCTL_CHILD_MISBAH_NOW=2026-12-27T13:20:00Z
      if [ "$1" = en ]; then set -- "$1" "$2" "(en)" en_US; else set -- "$1" "$2" "(ar)" ar_SA; fi
      xcrun simctl launch --terminate-running-process "$ID" $B -AppleLanguages "$3" -AppleLocale "$4" >/dev/null )
    sleep "${WAIT:-6}"; xcrun simctl io "$ID" screenshot "$OUT/$N-$1-$2.png" >/dev/null 2>&1; echo "$1 $2 ${SECONDS}s"
    [[ "$(xcrun simctl spawn "$ID" launchctl list)" == *"UIKitApplication:$B["* ]] || echo "error: CRASH $2"
  }
  WAIT=15 shot ar watch-prayer; for s in watch-beads watch-wird watch-read; do shot ar $s; done; for s in watch-prayer watch-beads watch-wird; do shot en $s; done
  kill $LOG; cat "$OUT/log-$N.txt" | grep -o "MISBAH.*" | sort | uniq -c; xcrun simctl shutdown "$ID"
done
true

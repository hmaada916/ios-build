#!/usr/bin/env bash
# لقطات من المحاكي: shots.sh <App.app> <مجلد> <اسم الجهاز...>
set -uo pipefail
APP="$1"; OUT="$2"; shift 2; mkdir -p "$OUT"
# كل أمر للمحاكي له حد زمني: لو علّق ينقطع ويكمّل اللي بعده بدل ما يوقف كل شي
xcrun() { perl -e 'alarm shift; exec @ARGV' "${LIMIT:-45}" /usr/bin/xcrun "$@" || { local r=$?; [ $r -lt 128 ] || echo "error: stuck $r: ${*:1:3}"; return $r; }; }
T0=$SECONDS
for DEV in "$@"; do
  ID="${UDID:-$(xcrun simctl list devices available | grep -E "^ *$DEV \(" | tail -1 | grep -oE '[0-9A-F-]{36}')}"; [ -n "$ID" ] || { echo "no $DEV"; continue; }
  LIMIT=240 xcrun simctl boot "$ID"; LIMIT=360 xcrun simctl bootstatus "$ID" -b >/dev/null; echo "booted $((SECONDS-T0))s"
  xcrun simctl status_bar "$ID" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
  LIMIT=240 xcrun simctl install "$ID" "$APP"
  command xcrun simctl spawn "$ID" log stream --predicate 'process == "Misbah" AND eventMessage CONTAINS "MISBAH"' > "$OUT/log-${DEV// /}.txt" 2>&1 & LOG=$!
  xcrun simctl privacy "$ID" grant location app.kon.nazm
  shot() { # اسم شاشة وقت تصنيف رقم
    [ -z "${ONLY:-}" ] || [[ "$1" =~ ^($ONLY) ]] || return 0
    local L="$OUT/log-${DEV// /}.txt" n; n=$(grep -c "MISBAH ready" "$L")
    ( export SIMCTL_CHILD_MISBAH_SHOT="$2" SIMCTL_CHILD_MISBAH_NOW="$3" SIMCTL_CHILD_MISBAH_CAT="${4:-morning}"; [ -z "${5:-}" ] || export SIMCTL_CHILD_MISBAH_INDEX="$5"
      [ "${L10N:-ar}" = en ] && set -- "(en)" en_US || set -- "(ar)" ar_SA
      xcrun simctl launch --terminate-running-process "$ID" app.kon.nazm -AppleLanguages "$1" -AppleLocale "$2" >/dev/null )
    for _ in $(seq 80); do [ "$(grep -c "MISBAH ready" "$L")" -gt "$n" ] && break; sleep 0.5; done
    [ "$(grep -c "MISBAH ready" "$L")" -gt "$n" ] || { echo "error: HANG $1"; sample Misbah 2 -file "$OUT/hang-$1.txt" >/dev/null 2>&1; }
    sleep "${WAIT:-3.5}"; [ -z "${UNTIL:-}" ] || for _ in $(seq "${TRIES:-18}"); do grep -qE "$UNTIL" "$OUT/log-${DEV// /}.txt" && break; sleep 5; done
    xcrun simctl io "$ID" screenshot "$OUT/${DEV// /}-$1.png" >/dev/null 2>&1; echo "$1 $((SECONDS-T0))s"
    local up; up="$(xcrun simctl spawn "$ID" launchctl list)"; [[ "$up" == *"UIKitApplication:app.kon.nazm["* ]] || echo "error: CRASH $1"
  }
  export SIMCTL_CHILD_MISBAH_NAFIS=1 SIMCTL_CHILD_MISBAH_DEMO=1
  A=2026-12-27T13:20:00Z; I=2026-12-27T17:30:00Z; F=2026-12-27T03:10:00Z; M=2026-12-27T15:10:00Z; D=2026-12-27T10:00:00Z
  # أول ما ينفتح التطبيق: فيديو قصير، عشان نشوف اللون من أول إطار
  if [ -z "${ONLY:-}" ] || [[ "00-launch" =~ ^($ONLY) ]]; then
    command xcrun simctl io "$ID" recordVideo --codec h264 --force "$OUT/00-launch.mp4" >/dev/null 2>&1 & V=$!; sleep 3
    for n in "$I" "$F"; do SIMCTL_CHILD_MISBAH_SHOT=today SIMCTL_CHILD_MISBAH_NOW="$n" xcrun simctl launch --terminate-running-process "$ID" app.kon.nazm -AppleLanguages "(ar)" -AppleLocale ar_SA >/dev/null; sleep 4; done
    kill -INT $V; for _ in $(seq 15); do kill -0 $V 2>/dev/null || break; sleep 1; done; kill -9 $V 2>/dev/null; ls -la "$OUT/00-launch.mp4"
  fi
  WAIT=12 shot 01-today today $A
  shot 00-splash splash $A
  shot 02-features features $A
  shot 03-quran quran $I
  WAIT=7 shot 04-page592 page $I morning 592
  shot 05-page1 page $I morning 1
  shot 06-page255 page $M morning 255
  shot 07-mark mark $I morning 293
  shot 08-ayahsheet ayahsheet $A morning 440
  shot 09-zoom zoom $I morning 562
  shot 10-hide hide $D morning 582
  WAIT=14 shot 11-recite recite $A morning 1
  shot 12-looks looks $I morning 592
  [ -z "${ONLY:-}" ] || for w in 0.1 0.5 1 1.6; do WAIT=$w shot "14-open-$w" page $I morning 592; done   # لحظة ما يطلع المصحف: لازم تبين 592 من أولها
  for t in black madinah sukkari amber turquoise agate lapis moon; do SIMCTL_CHILD_MISBAH_THEME=$t shot "13-theme-$t" page $I morning 592; done
  SIMCTL_CHILD_MISBAH_THEME=night shot 20-paywall paywall $M
  SIMCTL_CHILD_MISBAH_NAFIS=0 shot 20-paywall-free paywall $M
  SIMCTL_CHILD_MISBAH_NAFIS=0 WAIT=3 shot 20-hub-free features $A
  i=21; for f in khatma names duas prophet ruqyah own loved sunan friday ramadan umrah hajj adab calendar record cards voice times booklet icons lock; do WAIT=3 shot "$i-$f" feature $A $f; i=$((i+1)); done
  shot 50-today-fajr today $F
  shot 51-reader reader $A evening 7
  shot 52-done done $M evening
  shot 53-tasbih tasbih $D
  shot 54-athkar athkar $A
  shot 55-prayer prayer $M
  shot 56-settings settings $D
  for k in at pre iqama; do shot 57-alerts-$k alerts $M $k; done
  shot 61-coach coach $I morning 562
  shot 62-modes modes $I morning 562
  WAIT=7 shot 63-summary summary $I morning 562
  shot 64-hifz feature $A hifz
  SIMCTL_CHILD_MISBAH_NAFIS=0 shot 64-hifz-free feature $A hifz
  shot 66-test feature $A test
  shot 67-test-ask test-ask $A
  WAIT=7 shot 68-test-result test-result $A
  # الجديد في 3.0
  R=2027-02-20T13:20:00Z; RN=2027-02-20T22:30:00Z; RS=2027-02-20T01:40:00Z
  shot 70-plan feature $A plan
  WAIT=4 shot 70-lesson lesson $A
  shot 70-report report $A
  for f in family zakat qiyam hadith sync watch; do shot 71-$f feature $A $f; done
  shot 72-hadith-search hadith-search $A hadith
  shot 72-hadith-read hadith-read $A hadith
  shot 72-athkar-search athkar-search $A
  shot 72-voice-search voice-search $A
  shot 73-ramadan feature $R ramadan
  shot 73-ramadan-today today $R
  shot 73-ramadan-night feature $RN qiyam
  shot 73-ramadan-suhoor feature $RS ramadan
  # بالإنجليزي
  i=1; for x in "today $A" "features $A" "athkar $A" "tasbih $D" "quran $I" "prayer $M" "settings $D" "paywall $M" "report $A" "lesson $A" "hadith-search $A" "athkar-search $A" "modes $I" "summary $I" "ayahsheet $A" "looks $I"; do
    n=$(printf %02d $i); L10N=en shot "80-en-$n-${x%% *}" ${x} morning $([[ $x =~ ^(ayahsheet|looks|modes|summary) ]] && echo 562); i=$((i+1)); done
  i=21; for f in plan family khatma zakat qiyam sync watch calendar record cards times booklet lock umrah own loved ruqyah hifz test; do L10N=en WAIT=3 shot "81-en-$i-$f" feature $A $f; i=$((i+1)); done
  L10N=en shot 82-en-ramadan feature $R ramadan
  L10N=en shot 82-en-reader reader $A evening 7
  L10N=en shot 82-en-done done $M evening
  L10N=en shot 82-en-alerts alerts $M at
  TRIES=40 WAIT=15 UNTIL='listen (1:7|gave up)' shot 60-listen listen $A morning 1
  # الذكاء فعلًا: صوت قارئ حقيقي، ويلقى الآية ويكشف الآية الناقصة ويصحح الاختبار
  WAIT=8 UNTIL='listen (55:3|gave up)' shot 65-find feature $A find
  WAIT=2 UNTIL='halt stop|gave up' shot 69-slip slip $I morning 562
  WAIT=1 UNTIL='halt right|gave up' shot 69-right fix $I morning 562
  WAIT=3 UNTIL='recital recite|gave up' shot 69-fix fix $I morning 562
  WAIT=8 UNTIL='recital test|gave up' shot 69-test-voice test-voice $A
  grep -E "recital|gave up|fed" "$OUT/log-${DEV// /}.txt" | cut -c1-200; echo "ready: $(grep -oE "MISBAH ready .*" "$OUT/log-${DEV// /}.txt" | cut -d" " -f3- | tr "\n" ",")"
  kill $LOG; LIMIT=60 xcrun simctl shutdown "$ID"; echo "end $((SECONDS-T0))s"
  # أول تقرير تعطّل: السبب وأعلى الدوال
  R=$(ls -t ~/Library/Logs/DiagnosticReports/Misbah*.ips 2>/dev/null | tail -1); [ -z "$R" ] || python3 - "$R" <<'PY'
import json, sys
j = json.loads(open(sys.argv[1]).read().split("\n", 1)[1]); t = next((x for x in j["threads"] if x.get("triggered")), j["threads"][0])
print("error: crash", j.get("exception"), json.dumps(j.get("asi", {}), ensure_ascii=False)[:600])
for f in t["frames"][:22]: print("error:  ", j["usedImages"][f["imageIndex"]].get("name"), f.get("symbol"), f.get("sourceFile"), f.get("sourceLine"))
PY
done
true

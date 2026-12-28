#!/usr/bin/env bash
# ترجمة نسخة المحاكي. compile.sh [wait [last]]: wait = لو آخر ترجمة فشلت ينتظر commit جديد على main (6 دقايق بالكثير) ويعيد
set -uo pipefail
if [ "${1:-}" = wait ]; then
  [ -f out/broken ] || exit 0
  was=$(git rev-parse HEAD)
  for _ in $(seq "${FIX_TRIES:-72}"); do git fetch -q origin main 2>out/git.log || { echo "error: git fetch"; head -3 out/git.log; exit 1; }; [ "$(git rev-parse FETCH_HEAD)" = "$was" ] || break; sleep 5; done
  [ "$(git rev-parse FETCH_HEAD)" != "$was" ] || { echo "error: no fix came"; exit 1; }
  git reset -q --hard FETCH_HEAD; echo "now $(git log -1 --format=%h)"; Tools/gen.sh
fi
rm -f out/broken; T=$SECONDS
if ! xcodebuild -project Misbah.xcodeproj -scheme Misbah -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath build/dd \
  ONLY_ACTIVE_ARCH=YES ARCHS=arm64 -IDEBuildingContinueBuildingAfterErrors=YES build-for-testing > out/sim.log 2>&1; then
  grep -E "error:" out/sim.log | sort -u | grep -v '^ *|' | grep -v "couldn.t be opened because there is no such file" | cut -d: -f1-9 | sed 's#.*/misbah/##' | head -90; tail -3 out/sim.log; touch out/broken; echo "$((SECONDS-T))s"
  [ "${2:-}" != last ] || exit 1
  exit 0
fi
echo "built $((SECONDS-T))s"; grep -E "warning:" out/sim.log | grep misbah | sort -u | head -30 || true

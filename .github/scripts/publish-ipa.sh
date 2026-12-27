#!/usr/bin/env bash
# يحط IPA على فرع ipa-builds بدون ما يمسح ملفات التطبيقات الثانية. الفرع commit واحد دائمًا.
# الاستخدام: publish-ipa.sh <ملف.ipa أو مجلد لقطات> <الاسم>   ويحتاج GH_TOKEN
set -euo pipefail
IPA="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; NAME="$2"
URL="https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git"
for try in 1 2 3 4; do
  OUT="$(mktemp -d)"; cd "$OUT"; git init -q -b work
  git config user.name "github-actions[bot]"; git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
  OLD=""
  if git ls-remote --exit-code --heads "$URL" ipa-builds >/dev/null; then
    git fetch -q --depth 1 "$URL" ipa-builds; OLD="$(git rev-parse FETCH_HEAD)"; git checkout -q FETCH_HEAD -- .
  fi
  rm -f BUILD.txt Misbah-unsigned.ipa Misbah-BUILD.txt   # الاسم القديم قبل نَظْم
  if [ -d "$IPA" ]; then rm -rf "shots/$NAME"; mkdir -p shots; cp -R "$IPA" "shots/$NAME"; else cp "$IPA" "$NAME-unsigned.ipa"; fi
  printf 'branch: %s\ncommit: %s\nrun: %s\n' "$GITHUB_REF_NAME" "$GITHUB_SHA" "$GITHUB_RUN_ID" > "$NAME-BUILD.txt"
  shasum -a 256 ./*.ipa > SHA256.txt
  git add -A; git commit -qm "Unsigned IPA: $NAME from ${GITHUB_SHA:0:7}"
  if git push -q --force-with-lease="ipa-builds:$OLD" "$URL" work:ipa-builds; then exit 0; fi
  sleep $((try * 5))
done
exit 1

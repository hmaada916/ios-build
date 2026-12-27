# يمر على الأجهزة المطلوبة (TARGETS، ومعها EXTRA إذا OLD=yes): كل سطر «مجلد إصدار جهاز»، ويجهّز UDID
targets() {
  local a b c l
  while read -r a b c; do
    [ -n "$a" ] || continue
    UDID="$(/usr/bin/xcrun simctl list devices "iOS $b" available </dev/null | grep -F "$c (" | head -1 | grep -oE '[0-9A-F-]{36}' || true)"
    [ -n "$UDID" ] || UDID="$(/usr/bin/xcrun simctl create "$c" "$c" "com.apple.CoreSimulator.SimRuntime.iOS-${b/./-}" </dev/null)" || { echo "error: no $c on iOS $b"; continue; }
    export UDID; echo "== iOS $b, $c, $UDID"; "$1" "$a"
  done <<< "$TARGETS
$([ "${OLD:-}" != yes ] || echo "${EXTRA:-}")"
}

#!/bin/bash
# يفحص ملفات Misbah/Logic بدون ماك: Tools/check/run.sh <مجلد swift-wasm> [ملفات زيادة]
set -euo pipefail
W=$1; R=$(cd "$(dirname "$0")/../.." && pwd); T=$(mktemp -d)
"$W/usr/bin/swiftc" -target wasm32-unknown-wasi -sdk "$W/usr/share/wasi-sysroot" -static-stdlib -O "$R"/Misbah/Logic/*.swift "$R/Tools/check/main.swift" -o "$T/m.wasm" 2>&1 | grep -E "error|warning: var" || true
cat > "$T/run.mjs" <<'J'
import { WASI } from 'node:wasi'; import { readFileSync } from 'node:fs'
const w = new WASI({ version: 'preview1', args: ['m'] }); const m = await WebAssembly.compile(readFileSync(process.argv[2])); w.start(await WebAssembly.instantiate(m, w.getImportObject()))
J
(cat "$R/Misbah/Resources/Quran/mushaf-index.json"; echo) | node --no-warnings "$T/run.mjs" "$T/m.wasm"

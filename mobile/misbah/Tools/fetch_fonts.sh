#!/usr/bin/env bash
# خط المصحف الحديث QCF4 (مجمع الملك فهد، 1441هـ). ما ينحفظ بالمستودع: ينزل وقت البناء بنسخة وبصمة ثابتة.
# إذا ما نزل، المصحف يشتغل تلقائيًا بخط حفص الموجود داخل التطبيق.
set -euo pipefail
cd "$(dirname "$0")/.."; OUT="Misbah/Resources/QCF4"; mkdir -p "$OUT"
[ "$(ls "$OUT" | wc -l)" -ge 48 ] && exit 0
T="$(mktemp -d)"; curl -sfL --retry 4 -o "$T/p.tgz" https://registry.npmjs.org/quran-qcf4/-/quran-qcf4-1.1.0.tgz
GOT="$(openssl dgst -sha512 -binary "$T/p.tgz" | openssl base64 -A)"
[ "$GOT" = "TJOKlv7l6U+eFsgaJJVP1cMkW5FOxSayJR9UJGb0KPv/+HjEGEJBMqcvNaSda/AmKpRt44xoxw1arWJPPbuG+Q==" ] || { echo "font package hash mismatch"; exit 1; }
tar xzf "$T/p.tgz" -C "$T" package/fonts-woff2; cp "$T"/package/fonts-woff2/*.woff2 "$OUT/"; ls "$OUT" | wc -l

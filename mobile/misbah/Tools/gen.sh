#!/usr/bin/env bash
# يولّد مشروع Xcode. WATCH=no بدون تطبيق الساعة (للأجهزة القديمة اللي ما فيها نظام ساعة بالمحاكي)
set -e; cd "$(dirname "$0")/.."
if [ "${WATCH:-yes}" = no ]; then sed '/# WATCH/d' project.yml > project-nowatch.yml; xcodegen generate -q --spec project-nowatch.yml; else xcodegen generate -q; fi

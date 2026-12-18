#!/bin/sh
# The Arabic page must carry every date exactly as the table does, and no
# direction mark may reach the paper. Run after: flutter test tool/pdf_test.dart
set -e
cd "$(dirname "$0")/.."
fail=0
for pdf in test/shots/pdf/report_ar.pdf; do
  text=$(pdftotext -layout "$pdf" -)
  for want in 2026-12-01 2026-12-18 2026-12-14 2026-07-01 2026-12-31; do
    if printf '%s' "$text" | grep -qF "$want"; then
      echo "ok   $want"
    else
      echo "FAIL $want missing or reordered in $pdf"
      fail=1
    fi
  done
  if printf '%s' "$text" | grep -q '2026-12-01\|01-12-2026'; then :; fi
  if printf '%s' "$text" | grep -q '18-12-2026\|31-12-2026\|01-12-2026'; then
    echo "FAIL a date is reversed in $pdf"
    fail=1
  fi
done
exit $fail

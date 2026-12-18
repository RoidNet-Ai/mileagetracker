#!/bin/sh
# What actually landed on the Arabic page, checked from the file rather than
# by eye. Run after: flutter test tool/pdf_test.dart
#
# The extractor returns the page in visual order, with Arabic in presentation
# forms, so the text is normalised before it is compared: a line of a
# right-to-left page reads left to right as amount, then distance, then count,
# which is the mirror of the order an Arabic reader meets them in.
set -e
cd "$(dirname "$0")/.."
pdftotext -layout test/shots/pdf/report_ar.pdf /tmp/report_ar.txt
python3 - <<'PY'
import sys, unicodedata
raw = open('/tmp/report_ar.txt', encoding='utf-8').read()
text = unicodedata.normalize('NFKC', raw)
flat = ' '.join(text.split())
fail = []

for want in ('2026-12-01', '2026-12-18', '2026-12-14', '2026-07-01', '2026-12-31'):
    if want not in flat:
        fail.append('date missing or reordered: ' + want)
for bad in ('18-12-2026', '31-12-2026', '01-12-2026', '14-12-2026'):
    if bad in flat:
        fail.append('date reversed: ' + bad)

if 'كم' not in flat:
    fail.append('the unit word is missing or reversed')
if 'مك' in flat:
    fail.append('the unit word is reversed')

line = next((l for l in text.splitlines() if '$' in l and 'رحلات' in l), '')
if not line:
    fail.append('summary line not found')
else:
    i_amount, i_unit, i_trips = line.find('$'), line.find('كم'), line.find('رحلات')
    if not (i_amount < i_unit < i_trips):
        fail.append('summary items are not mirrored for a right-to-left page')

for f in fail:
    print('FAIL', f)
print('ok' if not fail else 'failed: %d' % len(fail))
sys.exit(1 if fail else 0)
PY

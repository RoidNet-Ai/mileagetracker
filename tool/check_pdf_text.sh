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

# Every distance on this page is a fraction, so the unit takes its singular
# form: ميل after 25.6, or كيلومتر if the same document reports kilometres. The
# document carries the unit of the trips it reports, and one document may not
# carry two, so at least one singular form must be there and neither may be
# reversed.
singles = ('كيلومتر', 'ميل')
if not any(u in flat for u in singles):
    fail.append('no singular unit word on the page')
for unit in singles:
    if unit in flat and unit[::-1] in flat:
        fail.append('unit reversed: ' + unit)
for plural in ('كيلومترات', 'أميال', 'كيلومتران', 'ميلان'):
    if plural in flat:
        fail.append('plural or dual used with a fraction: ' + plural)

# The extractor marks the direction changes it had to resolve; those marks are
# not part of the line.
line = next(
    (''.join(c for c in l if unicodedata.category(c) != 'Cf')
     for l in text.splitlines()
     if '$' in l and 'رحلات' in l),
    '',
)
if not line:
    fail.append('summary line not found')
else:
    i_trips = line.find('رحلات')
    i_unit = max(line.find('كيلومتر'), line.find('ميل'))
    i_amount = line.find('$')
    # Reading order on the page: the count, then the distance, then the amount.
    if not (i_trips < i_unit < i_amount):
        fail.append('summary items out of order: %r' % line.strip())

for f in fail:
    print('FAIL', f)
print('ok' if not fail else 'failed: %d' % len(fail))
sys.exit(1 if fail else 0)
PY

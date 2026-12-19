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

# The arithmetic on every page, checked from the file rather than from the
# values the app held in memory: the journeys must add up to the span between
# the first and last reading they print, and the business-use percentage must
# be the printed work distance over the printed period distance.
python3 - <<'PY'
import re, subprocess, sys

pages = ['report_au_logbook', 'report_au_outside', 'report_ca_recorded', 'report_en']
fail = []
for page in pages:
    txt = subprocess.run(['pdftotext', '-layout', f'test/shots/pdf/{page}.pdf', '-'],
                         capture_output=True, text=True).stdout
    flat = ' '.join(txt.split())

    total = re.search(r'(\d+) trips · ([\d.,]+) (km|mi)', flat)
    first = re.search(r'First reading in the range ([\d.,]+)', flat)
    last = re.search(r'Last reading in the range ([\d.,]+)', flat)
    if not (total and first and last):
        fail.append(f'{page}: the summary or the readings are missing')
        continue
    span = float(last.group(1).replace(',', '')) - float(first.group(1).replace(',', ''))
    printed_total = float(total.group(2).replace(',', ''))
    work_first = re.search(r'Work-related distance ([\d.,]+) km', flat)
    if 'outside the period, not counted' in flat:
        # This page prints the readings over the journeys it kept, so the
        # journeys' own total is deliberately larger than the span; what must
        # match the span is the distance it says is work-related.
        if work_first and abs(span - float(work_first.group(1).replace(',', ''))) > 0.5:
            fail.append(f'{page}: work distance {work_first.group(1)} does not cover the span {span:.1f}')
    elif abs(span - printed_total) > 0.5:
        fail.append(f'{page}: journeys {total.group(2)} do not cover the span {span:.1f}')

    work = re.search(r'Work-related distance ([\d.,]+) km', flat)
    pct = re.search(r'Business use over the period ([\d.]+) %', flat)
    if work and pct:
        denominator = re.search(
            r'Business use over the period [\d.]+ % \(([\d.,]+) km / ([\d.,]+) km\)', flat)
        if not denominator:
            fail.append(f'{page}: the business-use line has no denominator')
        else:
            w = float(denominator.group(1).replace(',', ''))
            d = float(denominator.group(2).replace(',', ''))
            if abs(w - float(work.group(1).replace(',', ''))) > 0.1:
                fail.append(f'{page}: work distance {work.group(1)} disagrees with {w}')
            if abs(round(w / d * 100, 1) - float(pct.group(1))) > 0.05:
                fail.append(f'{page}: percentage {pct.group(1)} is not {w}/{d}')

if fail:
    print('\n'.join(fail))
    sys.exit(1)
print('page arithmetic ok on', len(pages), 'pages')
PY

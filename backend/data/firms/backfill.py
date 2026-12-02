#!/usr/bin/env python3
"""Backfill Egypt FIRMS archive for a date range (10-day chunks, append+dedupe).
Usage: FIRMS_MAP_KEY=... python3 backfill.py <source> <start> <end>
e.g.   FIRMS_MAP_KEY=... python3 backfill.py MODIS_SP 2021-12-01 2025-11-30
Appends to egypt_<inst>_archive.csv; resumable via .progress_bf_<source>."""
import csv, datetime, os, sys, time, urllib.request

KEY = os.environ.get('FIRMS_MAP_KEY', '').strip()
if not KEY:
    sys.exit('FIRMS_MAP_KEY env var required')
SOURCE, START, END = sys.argv[1], sys.argv[2], sys.argv[3]
INST = {'MODIS_SP':'modis','VIIRS_SNPP_SP':'viirs_snpp','VIIRS_NOAA20_SP':'viirs_noaa20','VIIRS_NOAA21_SP':'viirs_noaa21'}[SOURCE]
BBOX = '24.5,22,36.5,32'
HERE = os.path.dirname(os.path.abspath(__file__))
PATH = os.path.join(HERE, f'egypt_{INST}_archive.csv')
PROG = os.path.join(HERE, f'.progress_bf_{SOURCE}')

s = datetime.date.fromisoformat(START)
end = datetime.date.fromisoformat(END)
if os.path.exists(PROG):
    s = max(s, datetime.date.fromisoformat(open(PROG).read().strip()))
if s > end:
    print('already done'); sys.exit(0)

seen = set(); fields = None
if os.path.exists(PATH):
    with open(PATH) as f:
        rd = csv.reader(f); fields = next(rd, None)
        for r in rd:
            if len(r) > 6: seen.add((r[0], r[1], r[5], r[6]))
out = open(PATH, 'a', newline='')
w = csv.writer(out)
if fields is None:
    fields = 'PENDING'
t0 = time.time(); n_req = 0; n_new = 0
d = s
while d <= end:
    span = min(5, (end - d).days + 1)
    url = f'https://firms.modaps.eosdis.nasa.gov/api/area/csv/{KEY}/{SOURCE}/{BBOX}/{span}/{d.isoformat()}'
    text = ''
    for attempt in range(3):
        try:
            with urllib.request.urlopen(url, timeout=45) as r:
                text = r.read().decode().strip()
            break
        except Exception as e:
            if attempt == 2: print(f'  {SOURCE} {d}: {e}', flush=True)
            time.sleep(2)
    if text and not text.startswith(('Invalid', 'No data')):
        rd = csv.reader(text.splitlines()); hdr = next(rd, None)
        if hdr and 'latitude' in hdr:
            if fields == 'PENDING':
                fields = hdr; w.writerow(hdr)
            for row in rd:
                if len(row) > 6:
                    k = (row[0], row[1], row[5], row[6])
                    if k not in seen:
                        seen.add(k); w.writerow(row); n_new += 1
            out.flush()
    d += datetime.timedelta(days=span)
    open(PROG, 'w').write(d.isoformat())
    n_req += 1
    time.sleep(0.5)
    if time.time() - t0 > 95:
        print(f'burst end: {n_req} req, +{n_new} rows, next {d}', flush=True)
        sys.exit(0)
print(f'DONE {SOURCE}: {n_req} req, +{n_new} new rows', flush=True)

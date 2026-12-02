#!/usr/bin/env python3
"""Pull Egypt FIRMS archive via the MAP_KEY API (area endpoint, Egypt bbox).
Key comes from the FIRMS_MAP_KEY env var only - never stored in the repo.
Usage: FIRMS_MAP_KEY=... python3 fetch_archive.py [days_back=365] [instrument]
Writes egypt_<instrument>_archive.csv next to this script, one instrument at a
time, appending chunk by chunk; rerunning continues with a fresh seen-set."""
import csv, datetime, os, sys, urllib.request

KEY = os.environ.get('FIRMS_MAP_KEY', '').strip()
if not KEY:
    sys.exit('FIRMS_MAP_KEY env var required')
DAYS = int(sys.argv[1]) if len(sys.argv) > 1 else 365
ONLY = sys.argv[2] if len(sys.argv) > 2 else None
BBOX = '24.5,22,36.5,32'
HERE = os.path.dirname(os.path.abspath(__file__))
SP = [('MODIS_SP', 'modis'), ('VIIRS_SNPP_SP', 'viirs_snpp'), ('VIIRS_NOAA20_SP', 'viirs_noaa20'), ('VIIRS_NOAA21_SP', 'viirs_noaa21')]
NRT = [('MODIS_NRT', 'modis'), ('VIIRS_SNPP_NRT', 'viirs_snpp'), ('VIIRS_NOAA20_NRT', 'viirs_noaa20'), ('VIIRS_NOAA21_NRT', 'viirs_noaa21')]

def availability(source):
    with urllib.request.urlopen(f'https://firms.modaps.eosdis.nasa.gov/api/data_availability/csv/{KEY}/{source}', timeout=30) as r:
        line = r.read().decode().strip().splitlines()[-1]
    _, lo, hi = line.split(',')
    return lo, hi

def pull(source, start, end, sink):
    d = start
    while d <= end:
        span = min(5, (end - d).days + 1)
        url = f'https://firms.modaps.eosdis.nasa.gov/api/area/csv/{KEY}/{source}/{BBOX}/{span}/{d.isoformat()}'
        text = ''
        for attempt in range(3):
            try:
                with urllib.request.urlopen(url, timeout=45) as r:
                    text = r.read().decode().strip()
                break
            except Exception as e:
                if attempt == 2:
                    print(f'  {source} {d}: {e}', flush=True)
        if text and not text.startswith('Invalid'):
            rd = csv.reader(text.splitlines())
            hdr = next(rd, None)
            if hdr and 'latitude' in hdr:
                sink(hdr, list(rd))
        d += datetime.timedelta(days=span)
        open(os.path.join(HERE, f'.progress_{source}'), 'w').write(d.isoformat())

today = datetime.date.today()
start_all = today - datetime.timedelta(days=DAYS)
done = set()
if ONLY == 'nrt':
    SOURCES = NRT
elif ONLY and ONLY.endswith('__sp'):
    SOURCES = SP
elif ONLY and ONLY.endswith('__nrt'):
    SOURCES = NRT
else:
    SOURCES = SP + NRT
WANT = ONLY.split('__')[0] if ONLY else None
for source, inst in SOURCES:
    if WANT and WANT != 'nrt' and inst != WANT:
        continue
    if inst in done:
        continue
    lo, hi = availability(source)
    lo_d, hi_d = datetime.date.fromisoformat(lo), datetime.date.fromisoformat(hi)
    s, e = max(start_all, lo_d), min(today, hi_d)
    if s > e:
        continue
    prog = os.path.join(HERE, f'.progress_{source}')
    if os.path.exists(prog):
        s = max(s, datetime.date.fromisoformat(open(prog).read().strip()))
    if s > e:
        continue
    path = os.path.join(HERE, f'egypt_{inst}_archive.csv')
    fields, rows, seen = None, [], set()
    if os.path.exists(path):
        with open(path) as f:
            rd = csv.reader(f)
            fields = next(rd, None)
            rows = list(rd)
        seen = {(r[0], r[1], r[5], r[6] if len(r) > 6 else '') for r in rows}
    holder = {'fields': fields}
    def flush():
        if holder['fields']:
            with open(path, 'w', newline='') as f:
                w = csv.writer(f)
                w.writerow(holder['fields'])
                w.writerows(sorted(rows, key=lambda r: r[5]))
    def sink(hdr, new_rows):
        if holder['fields'] is None:
            holder['fields'] = hdr
        for row in new_rows:
            key = (row[0], row[1], row[5], row[6] if len(row) > 6 else '')
            if key not in seen:
                seen.add(key)
                rows.append(row)
        flush()
    pull(source, s, e, sink)
    fields = holder['fields']
    if fields:
        flush()
        dates = sorted({r[5] for r in rows})
        print(f'{inst}: {len(rows)} rows, {dates[0]} .. {dates[-1]}', flush=True)
    done.add(inst)

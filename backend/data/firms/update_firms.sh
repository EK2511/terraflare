#!/bin/bash
# Refresh Egypt FIRMS data (NASA LANCE FIRMS open active-fire feeds, filtered to Egypt bbox).
# Egypt bbox: lat 22.0-32.0, lon 24.5-36.5. No API key needed for these feeds.
set -e
cd "$(dirname "$0")"
BASE="https://firms.modaps.eosdis.nasa.gov/data/active_fire"
DL() { curl -s -m 110 -o "/tmp/$2" "$BASE/$1" && echo "ok $2 $(wc -c < /tmp/$2)"; }
DL "modis-c6.1/csv/MODIS_C6_1_Global_24h.csv" m24.csv
DL "modis-c6.1/csv/MODIS_C6_1_Global_7d.csv" m7.csv
DL "noaa-20-viirs-c2/csv/J1_VIIRS_C2_Global_24h.csv" j1_24.csv
DL "noaa-20-viirs-c2/csv/J1_VIIRS_C2_Global_7d.csv" j1_7.csv
DL "noaa-21-viirs-c2/csv/J2_VIIRS_C2_Global_24h.csv" j2_24.csv
python3 - <<'PY'
import csv
def filt(src, dst):
    with open(src) as f:
        r = csv.DictReader(f); fields = r.fieldnames
        rows = [x for x in r if x.get('latitude') and 22.0 <= float(x['latitude']) <= 32.0 and 24.5 <= float(x['longitude']) <= 36.5]
    with open(dst,'w',newline='') as f:
        w = csv.DictWriter(f, fieldnames=fields); w.writeheader(); w.writerows(rows)
    print(dst, len(rows), 'rows')
filt('/tmp/m24.csv','egypt_modis_24h.csv')
filt('/tmp/m7.csv','egypt_modis_7d.csv')
filt('/tmp/j1_24.csv','egypt_viirs_noaa20_24h.csv')
filt('/tmp/j1_7.csv','egypt_viirs_noaa20_7d.csv')
filt('/tmp/j2_24.csv','egypt_viirs_noaa21_24h.csv')
PY
date -u +"updated %Y-%m-%dT%H:%M:%SZ"

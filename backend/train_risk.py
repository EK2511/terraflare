#!/usr/bin/env python3
"""TerraFlare fire-risk model: P(>=1 FIRMS detection in cell in next 30 days).
Pure stdlib. Logistic regression on spatiotemporal features, time-based split."""
import csv, json, math, os, random
from bisect import bisect_left
from datetime import date, timedelta

BASE = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'data', 'firms')
LAT0, LON0, STEP = 22.0, 24.5, 0.25
NLAT = int((32.0 - LAT0) / STEP)   # 40
NLON = int((36.5 - LON0) / STEP)   # 48
D0 = date(2021, 12, 1)
D1 = date(2026, 12, 1)

def load():
    events = {}  # (ci, cj, ordinal) -> 1  (deduped fire events)
    files = {'egypt_modis_archive.csv': 'modis', 'egypt_viirs_snpp_archive.csv': 'viirs',
             'egypt_viirs_noaa20_archive.csv': 'viirs', 'egypt_viirs_noaa21_archive.csv': 'viirs'}
    raw = kept = 0
    for fn, kind in files.items():
        with open(os.path.join(BASE, fn)) as f:
            for row in csv.DictReader(f):
                raw += 1
                try:
                    lat, lon = float(row['latitude']), float(row['longitude'])
                    acq = date.fromisoformat(row['acq_date'])
                except Exception:
                    continue
                if kind == 'modis':
                    try:
                        if float(row.get('confidence') or 0) < 30: continue
                    except ValueError: continue
                    if row.get('type') not in ('0', ''): continue
                else:
                    if (row.get('confidence') or '').strip().lower() in ('l', 'low'): continue
                if not (LAT0 <= lat < 32.0 and LON0 <= lon < 36.5): continue
                ci, cj = int((lat - LAT0) / STEP), int((lon - LON0) / STEP)
                events[(ci, cj, acq.toordinal())] = 1
                kept += 1
    return events, raw, kept

def main():
    events, raw, kept = load()
    # per-cell sorted event ordinals
    cells = {}
    for (ci, cj, o) in events:
        cells.setdefault((ci, cj), []).append(o)
    for v in cells.values(): v.sort()
    active_cells = list(cells.keys())

    def cnt(ci, cj, a, b):
        v = cells.get((ci, cj))
        if not v: return 0
        return bisect_left(v, b) - bisect_left(v, a)

    # samples: month-starts 2023-01 (full 30d/90d/prior-year history) to 2026-11
    samples = []
    starts = [date(y, m, 1) for y in (2023, 2024, 2025, 2026) for m in range(1, 13)
              if (y, m) <= (2026, 11)]
    for (ci, cj) in active_cells:
        for ms in starts:
            o = ms.toordinal()
            t30, t90, ty = cnt(ci, cj, o - 30, o), cnt(ci, cj, o - 90, o), cnt(ci, cj, o - 395, o - 335)
            n90 = sum(cnt(ci + di, cj + dj, o - 90, o) for di in (-1, 0, 1) for dj in (-1, 0, 1) if (di, dj) != (0, 0))
            y = 1 if cnt(ci, cj, o, o + 30) > 0 else 0
            samples.append(([t30, t90, ty, n90, ms.month], y, ms))
    random.seed(7); random.shuffle(samples)
    split = date(2026, 6, 1)
    train = [s for s in samples if s[2] < split]
    val = [s for s in samples if s[2] >= split]
    # subsample train negatives to <= 2x positives (pure-python GD cost cap)
    pos = [s for s in train if s[1] == 1]; neg = [s for s in train if s[1] == 0]
    random.shuffle(neg)
    train = pos + neg[:min(len(neg), 2 * len(pos), 40000)]
    random.shuffle(train)
    NF = 7  # t30,t90,ty,n90,total_rate,sin,cos

    def feats(s):
        t30, t90, ty, n90, m = s[0]
        tot = len(cells.get((ci0, cj0), [])) if False else 0
        return [t30, t90, ty, n90, math.sin(2 * math.pi * m / 12), math.cos(2 * math.pi * m / 12)]

    # standardize on train
    X = [feats(s) for s in train]
    mu = [sum(x[k] for x in X) / len(X) for k in range(6)]
    sd = [max(1e-6, math.sqrt(sum((x[k] - mu[k]) ** 2 for x in X) / len(X))) for k in range(6)]
    def norm(x): return [(x[k] - mu[k]) / sd[k] for k in range(6)]

    w = [0.0] * 6; b0 = 0.0
    lr, l2, iters = 0.5, 1e-4, 800
    n = len(train)
    for it in range(iters):
        gw = [0.0] * 6; gb = 0.0
        for x, s in zip(X, train):
            xn = norm(x)
            z = b0 + sum(w[k] * xn[k] for k in range(6))
            p = 1 / (1 + math.exp(-max(-30, min(30, z))))
            e = p - s[1]
            gb += e
            for k in range(6): gw[k] += e * xn[k]
        for k in range(6): w[k] -= lr * (gw[k] / n + l2 * w[k])
        b0 -= lr * gb / n
        if it in (1500, 2500): lr *= 0.5

    def predict(s):
        xn = norm(feats(s))
        return 1 / (1 + math.exp(-max(-30, min(30, b0 + sum(w[k] * xn[k] for k in range(6))))))

    def metrics(ds, fn):
        ps = [(fn(s), s[1]) for s in ds]
        n1 = sum(y for _, y in ps); n0 = len(ps) - n1
        srt = sorted(ps, key=lambda t: t[0])
        rs = 0.0
        for i, (p, y) in enumerate(srt):
            if y: rs += i + 1
        auc = (rs - n1 * (n1 + 1) / 2) / (n1 * n0) if n1 and n0 else None
        brier = sum((p - y) ** 2 for p, y in ps) / len(ps)
        ll = -sum(y * math.log(max(1e-9, p)) + (1 - y) * math.log(max(1e-9, 1 - p)) for p, y in ps) / len(ps)
        TH = 0.5
        tp = sum(1 for p, y in ps if p >= TH and y); fp = sum(1 for p, y in ps if p >= TH and not y)
        fn_ = sum(1 for p, y in ps if p < TH and y)
        acc = sum(1 for p, y in ps if (p >= TH) == bool(y)) / len(ps)
        return {'n': len(ps), 'positives': n1, 'auc': round(auc, 4) if auc else None,
                'brier': round(brier, 4), 'logloss': round(ll, 4),
                'threshold': TH, 'accuracy': round(acc, 4),
                'precision': round(tp / (tp + fp), 4) if tp + fp else None,
                'recall': round(tp / (tp + fn_), 4) if tp + fn_ else None}

    # climatology baseline: per-cell month-of-year rate from train months (Dec 2025-Aug 2026 window)
    def clim(s):
        (t30, t90, ty, n90, m) = s[0]
        # empirical: trailing90 rate scaled + prior-year same month, blended
        return min(0.99, max(0.01, (ty * 0.6 + t90 * (30 / 90) * 0.4) / 30 * 30 / 30 * min(1.0, (ty + t30 + t90) / 3 + 0.05)))

    # simpler honest baseline: predict from trailing-90 rate alone
    def clim2(s):
        t90 = s[0][1]
        return min(0.99, 1 - math.exp(-t90 / 3))

    mt = metrics(train, predict); mv = metrics(val, predict)
    mb = metrics(val, clim2)

    # current grid probabilities (as of D1)
    o = D1.toordinal()
    grid = []
    for (ci, cj) in active_cells:
        t30, t90, ty = cnt(ci, cj, o - 30, o), cnt(ci, cj, o - 90, o), cnt(ci, cj, o - 395, o - 335)
        n90 = sum(cnt(ci + di, cj + dj, o - 90, o) for di in (-1, 0, 1) for dj in (-1, 0, 1) if (di, dj) != (0, 0))
        p = predict(([t30, t90, ty, n90, 12], 0, D1))
        grid.append({'lat': round(LAT0 + (ci + 0.5) * STEP, 3), 'lon': round(LON0 + (cj + 0.5) * STEP, 3),
                     'p30': round(p, 3), 'n30': t30, 'n1y': len(cells[(ci, cj)])})

    # named regions (bbox: lat0,lat1,lon0,lon1)
    REGIONS = {
        'القاهرة الكبرى': (29.8, 30.3, 31.0, 31.6), 'المعادي': (29.93, 30.03, 31.22, 31.32),
        'حلوان': (29.75, 29.93, 31.2, 31.4), 'التجمع': (29.98, 30.1, 31.35, 31.6),
        'وسط البلد': (30.03, 30.07, 31.22, 31.27), 'مدينة نصر': (30.04, 30.10, 31.30, 31.38),
        'شبرا': (30.05, 30.15, 31.2, 31.3), 'الهرم': (29.95, 30.05, 31.08, 31.2),
        'الإسكندرية': (30.9, 31.35, 29.7, 30.2), 'بورسعيد': (31.2, 31.4, 32.2, 32.4),
        'الفيوم': (29.2, 29.6, 30.6, 31.0), 'المنيا': (28.0, 28.8, 30.5, 31.0),
        'الأقصر': (25.5, 25.9, 32.5, 32.8), 'البحر الأحمر': (24.0, 27.5, 33.0, 36.4),
    }
    regions = {}
    for name, (a0, a1, l0, l1) in REGIONS.items():
        # A district is smaller than a 0.25 degree cell, so use every active cell that
        # overlaps its box, weighted by the overlapping area (cells with no detections in 5 years are not in the grid).
        H = STEP / 2
        ws = []
        for g in grid:
            oa = max(0.0, min(a1, g['lat'] + H) - max(a0, g['lat'] - H)) * max(0.0, min(l1, g['lon'] + H) - max(l0, g['lon'] - H))
            if oa > 0: ws.append((g, oa))
        if not ws:
            regions[name] = {'p30': None, 'level': 'منخفض', 'n30': 0, 'n1y': 0}
            continue
        tw = sum(w_ for _, w_ in ws)
        p = sum(g['p30'] * w_ for g, w_ in ws) / tw
        n30 = sum(g['n30'] for g, _ in ws); n1y = sum(g['n1y'] for g, _ in ws)
        level = 'مرتفع' if p >= 0.6 else ('متوسط' if p >= 0.3 else 'منخفض')
        regions[name] = {'p30': round(p, 3), 'level': level, 'n30': n30, 'n1y': n1y, 'cells': len(ws), 'method': 'overlap'}

    out = {'generatedAt': D1.isoformat(), 'model': 'logistic-0.25deg-grid-30d-5y',
           'sources': {'raw': raw, 'kept': kept, 'cells': len(active_cells)},
           'dataWindow': {'start': '2021-12-01', 'end': D1.isoformat(), 'years': 5,
                          'noaa21_from': '2023-03-01'},
           'split': {'train': '2023-01..2026-05', 'validation': '2026-06..2026-11'},
           'train': mt, 'validation': mv, 'baseline_trailing90': mb,
           'regions': regions, 'grid': grid,
           'regionBounds': {k: [a0, a1, l0, l1] for k, (a0, a1, l0, l1) in REGIONS.items()},
           'limits': ['FIRMS thermal anomalies only; no weather/vegetation/land-use data',
                      'five years of history (Dec 2021 - Nov 2026); NOAA-21 only from Mar 2023',
                      'relative risk of satellite-detected thermal activity, not of a damaging fire',
                      'SNPP standard archive lags about a month; NOAA-20/21 cover the full window',
                      'thermal detections include industrial heat sources (cement, steel, flares), so urban Cairo cells saturate near 100%',
                      'named districts are smaller than the 0.25 degree cells, so a district inherits the area-weighted probability of the cells that overlap it']}
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'data', 'risk_model.json'), 'w') as f:
        json.dump(out, f, ensure_ascii=False)
    print(json.dumps({'train': mt, 'validation': mv, 'baseline': mb,
                      'regions': {k: v for k, v in regions.items()}}, ensure_ascii=False, indent=1)[:2400])

main()

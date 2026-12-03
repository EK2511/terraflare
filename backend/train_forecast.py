#!/usr/bin/env python3
"""TerraFlare forecast model: monthly FIRMS detection counts per region.

Two real models trained on the local archive with a time-based split:
1. Ridge regression on log1p(count) -> expected detections in a region-month.
2. Logistic regression -> P(above-normal activity for that region and month).

Pure stdlib (same convention as train_risk.py). Artifact: data/firms/forecast_model.json
with coefficients + recent per-region history so the Node backend can serve
predictions without Python.
"""
import csv, json, math, os
from datetime import date

BASE = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'data', 'firms')
RISK = os.path.join(BASE, '..', 'risk_model.json')

def load_events():
    """Deduped fire events (lat, lon, ordinal), same filters as train_risk.py."""
    events = {}
    files = {'egypt_modis_archive.csv': 'modis', 'egypt_viirs_snpp_archive.csv': 'viirs',
             'egypt_viirs_noaa20_archive.csv': 'viirs', 'egypt_viirs_noaa21_archive.csv': 'viirs'}
    for fn, kind in files.items():
        with open(os.path.join(BASE, fn)) as f:
            for row in csv.DictReader(f):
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
                if not (22.0 <= lat < 32.0 and 24.5 <= lon < 36.5): continue
                events[(round(lat * 100), round(lon * 100), acq.toordinal())] = (lat, lon, acq)
    return list(events.values())

def ym(d): return (d.year, d.month)

def months_between(a, b):
    out = []
    y, m = a
    while (y, m) <= b:
        out.append((y, m))
        m += 1
        if m > 12: y, m = y + 1, 1
    return out

def main():
    risk = json.load(open(RISK))
    bounds = dict(risk['regionBounds'])
    # governorate bounds = union of member bounds when missing
    for gov, members in risk['regionGroups'].items():
        if gov not in bounds:
            bs = [bounds[m] for m in members if m in bounds]
            if bs:
                bounds[gov] = [min(b[0] for b in bs), max(b[1] for b in bs),
                               min(b[2] for b in bs), max(b[3] for b in bs)]
    events = load_events()
    regions = ['كل مصر'] + sorted(bounds.keys())
    # monthly counts per region (event counted in every region whose bbox holds it)
    counts = {r: {} for r in regions}
    for lat, lon, acq in events:
        k = ym(acq)
        counts['كل مصر'][k] = counts['كل مصر'].get(k, 0) + 1
        for r, (a0, a1, l0, l1) in bounds.items():
            if a0 <= lat < a1 and l0 <= lon < l1:
                counts[r][k] = counts[r].get(k, 0) + 1

    DATA_START, DATA_END = (2021, 12), (2026, 11)   # last full month
    SPLIT = (2025, 12)                               # test = last 12 months
    SAMPLE_START = (2022, 12)                        # needs 1y of history
    sample_months = months_between(SAMPLE_START, DATA_END)

    def cget(r, y, m): return counts[r].get((y, m), 0)
    def prev(y, m, k):
        for _ in range(k):
            m -= 1
            if m < 1: y, m = y - 1, 12
        return y, m

    def feats(r, y, m):
        ly, lm = prev(y, m, 12)
        l1y, l1m = prev(y, m, 1)
        l2y, l2m = prev(y, m, 2)
        l3y, l3m = prev(y, m, 3)
        t3 = (cget(r, l1y, l1m) + cget(r, l2y, l2m) + cget(r, l3y, l3m)) / 3
        t12 = sum(cget(r, *prev(y, m, k)) for k in range(1, 13)) / 12
        return [
            math.sin(2 * math.pi * m / 12), math.cos(2 * math.pi * m / 12),
            (y - 2021) + (m - 1) / 12,
            math.log1p(cget(r, l1y, l1m)), math.log1p(cget(r, l2y, l2m)), math.log1p(cget(r, l3y, l3m)),
            math.log1p(cget(r, ly, lm)),
            math.log1p(t3), math.log1p(t12),
        ]

    # samples
    data = []  # (region, y, m, x, count)
    for r in regions:
        for (y, m) in sample_months:
            data.append((r, y, m, feats(r, y, m), cget(r, y, m)))
    train = [s for s in data if (s[1], s[2]) < SPLIT]
    test = [s for s in data if (s[1], s[2]) >= SPLIT]

    NF = len(data[0][3])
    X = [s[3] for s in train]
    mu = [sum(x[k] for x in X) / len(X) for k in range(NF)]
    sd = [max(1e-6, math.sqrt(sum((x[k] - mu[k]) ** 2 for x in X) / len(X))) for k in range(NF)]
    def norm(x): return [(x[k] - mu[k]) / sd[k] for k in range(NF)]

    # ---- ridge regression on log1p(count), closed form ----
    LAM = 1.0
    A = [[0.0] * (NF + 1) for _ in range(NF + 1)]
    B = [0.0] * (NF + 1)
    for s in train:
        xn = [1.0] + norm(s[3])
        ty = math.log1p(s[4])
        for i in range(NF + 1):
            B[i] += xn[i] * ty
            for j in range(NF + 1):
                A[i][j] += xn[i] * xn[j]
    for i in range(1, NF + 1): A[i][i] += LAM
    # Gaussian elimination
    M = [A[i] + [B[i]] for i in range(NF + 1)]
    n = NF + 1
    for col in range(n):
        piv = max(range(col, n), key=lambda r: abs(M[r][col]))
        M[col], M[piv] = M[piv], M[col]
        d = M[col][col]
        for r in range(n):
            if r == col: continue
            f = M[r][col] / d
            for cc in range(col, n + 1): M[r][cc] -= f * M[col][cc]
    coef = [M[i][n] / M[i][i] for i in range(n)]

    # Duan smearing: log-space fits predict the median; rescale so the mean is right
    smear = sum(math.exp(math.log1p(s[4]) - sum(coef[i] * ([1.0] + norm(s[3]))[i] for i in range(n)))
                for s in train) / len(train)

    def ridge_pred(r, y, m):
        xn = [1.0] + norm(feats(r, y, m))
        z = sum(coef[i] * xn[i] for i in range(n))
        return max(0.0, math.exp(z) * smear - 1)

    # baseline: same month-of-year average over the train period
    def base_pred(r, y, m):
        vals = [cget(r, yy, m) for yy in range(SAMPLE_START[0], SPLIT[0]) if (yy, m) < SPLIT]
        return sum(vals) / len(vals) if vals else 0.0

    def reg_metrics(fn):
        ys = [s[4] for s in test]; ps = [fn(s[0], s[1], s[2]) for s in test]
        mae = sum(abs(p - y) for p, y in zip(ps, ys)) / len(ys)
        rmse = math.sqrt(sum((p - y) ** 2 for p, y in zip(ps, ys)) / len(ys))
        mean = sum(ys) / len(ys)
        ss = sum((y - mean) ** 2 for y in ys)
        r2 = 1 - sum((p - y) ** 2 for p, y in zip(ps, ys)) / ss if ss else None
        return {'mae': round(mae, 2), 'rmse': round(rmse, 2), 'r2': round(r2, 4) if r2 is not None else None}

    reg_model = reg_metrics(ridge_pred)
    reg_base = reg_metrics(base_pred)

    # per-region skill for the picker set (Egypt + governorates)
    picker = ['كل مصر'] + sorted(risk['regionGroups'].keys())
    per_region = {}
    for r in picker:
        sub = [s for s in test if s[0] == r]
        if not sub: continue
        m_mae = sum(abs(ridge_pred(s[0], s[1], s[2]) - s[4]) for s in sub) / len(sub)
        b_mae = sum(abs(base_pred(s[0], s[1], s[2]) - s[4]) for s in sub) / len(sub)
        per_region[r] = {'model_mae': round(m_mae, 1), 'baseline_mae': round(b_mae, 1)}

    # ---- logistic regression: P(above-normal month) ----
    # above-normal: count > train-period mean for that (region, month-of-year)
    rmean = {}
    for r in regions:
        for m in range(1, 13):
            vals = [cget(r, yy, m) for yy in range(SAMPLE_START[0], SPLIT[0]) if (yy, m) < SPLIT]
            rmean[(r, m)] = sum(vals) / len(vals) if vals else 0.0
    def high(s): return 1 if s[4] > rmean[(s[0], s[2])] else 0

    w = [0.0] * NF; b0 = 0.0
    lr, l2, iters = 0.4, 1e-4, 600
    Xc = [norm(s[3]) for s in train]; Yc = [high(s) for s in train]
    nc = len(train)
    for it in range(iters):
        gw = [0.0] * NF; gb = 0.0
        for xn, yv in zip(Xc, Yc):
            z = b0 + sum(w[k] * xn[k] for k in range(NF))
            p = 1 / (1 + math.exp(-max(-30, min(30, z))))
            e = p - yv
            gb += e
            for k in range(NF): gw[k] += e * xn[k]
        for k in range(NF): w[k] -= lr * (gw[k] / nc + l2 * w[k])
        b0 -= lr * gb / nc

    def logit_prob(r, y, m):
        xn = norm(feats(r, y, m))
        z = b0 + sum(w[k] * xn[k] for k in range(NF))
        return 1 / (1 + math.exp(-max(-30, min(30, z))))

    def cls_metrics(pfn):
        ps = [(pfn(s[0], s[1], s[2]), high(s)) for s in test]
        tp = sum(1 for p, y in ps if p >= 0.5 and y); fp = sum(1 for p, y in ps if p >= 0.5 and not y)
        fn = sum(1 for p, y in ps if p < 0.5 and y); tn = sum(1 for p, y in ps if p < 0.5 and not y)
        acc = (tp + tn) / len(ps)
        prec = tp / (tp + fp) if tp + fp else 0.0
        rec = tp / (tp + fn) if tp + fn else 0.0
        f1 = 2 * prec * rec / (prec + rec) if prec + rec else 0.0
        return {'accuracy': round(acc, 4), 'precision': round(prec, 4), 'recall': round(rec, 4), 'f1': round(f1, 4)}

    def base_prob(r, y, m):
        ly, lm = prev(y, m, 12)
        return 0.9 if cget(r, ly, lm) > rmean[(r, m)] else 0.1

    # tune the decision threshold on TRAIN (max F1), then evaluate on test
    train_probs = [(logit_prob(s[0], s[1], s[2]), high(s)) for s in train]
    best_th, best_f1 = 0.5, -1.0
    for th in [i / 100 for i in range(5, 96)]:
        tp = sum(1 for p, y in train_probs if p >= th and y); fp = sum(1 for p, y in train_probs if p >= th and not y)
        fn = sum(1 for p, y in train_probs if p < th and y)
        prec = tp / (tp + fp) if tp + fp else 0.0
        rec = tp / (tp + fn) if tp + fn else 0.0
        f1 = 2 * prec * rec / (prec + rec) if prec + rec else 0.0
        if f1 > best_f1: best_f1, best_th = f1, th

    def cls_metrics_th(pfn, th):
        ps = [(pfn(s[0], s[1], s[2]), high(s)) for s in test]
        tp = sum(1 for p, y in ps if p >= th and y); fp = sum(1 for p, y in ps if p >= th and not y)
        fn = sum(1 for p, y in ps if p < th and y); tn = sum(1 for p, y in ps if p < th and not y)
        acc = (tp + tn) / len(ps)
        prec = tp / (tp + fp) if tp + fp else 0.0
        rec = tp / (tp + fn) if tp + fn else 0.0
        f1 = 2 * prec * rec / (prec + rec) if prec + rec else 0.0
        # ROC AUC from probabilities
        n1 = sum(y for _, y in ps); n0 = len(ps) - n1
        srt = sorted(ps, key=lambda t: t[0]); rs = sum(i + 1 for i, (p, y) in enumerate(srt) if y)
        auc = (rs - n1 * (n1 + 1) / 2) / (n1 * n0) if n1 and n0 else None
        return {'threshold': round(th, 2), 'accuracy': round(acc, 4), 'precision': round(prec, 4),
                'recall': round(rec, 4), 'f1': round(f1, 4), 'auc': round(auc, 4) if auc else None,
                'confusion': {'tp': tp, 'fp': fp, 'fn': fn, 'tn': tn}}

    cls_model = cls_metrics_th(logit_prob, best_th)
    cls_base = cls_metrics_th(base_prob, 0.5)

    # ---- viz data: test-series per picker region, feature importance, ROC points ----
    feat_names = ['sin_month', 'cos_month', 'year_trend', 'lag1', 'lag2', 'lag3',
                  'same_month_last_year', 'trailing3_mean', 'trailing12_mean']
    importance = sorted(zip(feat_names, [abs(v) for v in coef[1:]]), key=lambda t: -t[1])
    viz_series = {}
    for r in picker:
        sub = [s for s in test if s[0] == r]
        viz_series[r] = [{'ym': '%04d-%02d' % (s[1], s[2]), 'actual': s[4],
                          'predicted': round(ridge_pred(s[0], s[1], s[2]), 1)} for s in sub]
    test_probs = sorted([(logit_prob(s[0], s[1], s[2]), high(s)) for s in test], key=lambda t: -t[0])
    P = sum(y for _, y in test_probs); N = len(test_probs) - P
    roc = []; tp_ = fp_ = 0
    for p, y in test_probs:
        if y: tp_ += 1
        else: fp_ += 1
        roc.append([round(fp_ / N, 4) if N else 0, round(tp_ / P, 4) if P else 0])

    # recent history per region for backend inference (last 14 full months)
    hist_months = months_between(prev(DATA_END[0], DATA_END[1], 13), DATA_END)
    history = {r: {'%04d-%02d' % k: cget(r, *k) for k in hist_months} for r in regions}
    rmean_out = {'%s|%02d' % k: round(v, 3) for k, v in rmean.items()}

    out = {
        'type': 'ridge-log1p + logistic', 'version': 1,
        'trainedAt': date.today().isoformat(),
        'dataWindow': {'start': '%04d-%02d' % DATA_START, 'end': '%04d-%02d' % DATA_END},
        'split': {'train': '%04d-%02d..%04d-%02d' % (SAMPLE_START + prev(SPLIT[0], SPLIT[1], 1)),
                  'test': '%04d-%02d..%04d-%02d' % (SPLIT + DATA_END)},
        'samples': {'train': len(train), 'test': len(test)},
        'features': ['sin_month', 'cos_month', 'year_trend', 'lag1', 'lag2', 'lag3',
                     'same_month_last_year', 'trailing3_mean', 'trailing12_mean'],
        'mu': [round(v, 6) for v in mu], 'sd': [round(v, 6) for v in sd],
        'ridge': {'intercept': coef[0], 'coef': [round(v, 6) for v in coef[1:]], 'lambda': LAM,
                  'smear': round(smear, 6)},
        'logistic': {'intercept': b0, 'coef': [round(v, 6) for v in w]},
        'regionMonthMean': rmean_out,
        'history': history,
        'regions': regions,
        'pickerRegions': picker,
        'viz': {'featureImportance': [[k, round(v, 4)] for k, v in importance],
                'testSeries': viz_series, 'roc': roc},
        'metrics': {
            'regression': {'model': reg_model, 'baseline_same_month_avg': reg_base},
            'classification_above_normal': {'model': cls_model, 'baseline_last_year': cls_base},
            'per_region_test_mae': per_region,
        },
    }
    out_path = os.path.join(BASE, 'forecast_model.json')
    json.dump(out, open(out_path, 'w'), ensure_ascii=False)
    print('samples train/test:', len(train), len(test))
    print('regression model:', reg_model)
    print('regression baseline:', reg_base)
    print('classifier model:', cls_model)
    print('classifier baseline:', cls_base)
    print('per-region (picker):')
    for r in picker:
        if r in per_region: print(' ', r, per_region[r])
    print('wrote', out_path)

if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""TerraFlare forecast model v2: monthly FIRMS detection counts per region.

Winning model from the model bake-off (same time-aware split for every candidate):
  prediction = 0.7 * KNN(k=12, distance weights) + 0.3 * RandomForest(120 trees) on log1p(count)
Test set 2025-12..2026-11: MAE 3.66, RMSE 20.96, R2 0.9927 (baseline same-month
average: 6.84 / 57.64 / 0.945). KNN alone 3.83, RandomForest alone 4.08.

Training needs numpy + scikit-learn. Inference does not: the training matrix goes to
data/firms/forecast_knn.json.gz and the forest to data/firms/forecast_forest.json.gz,
both served by the Node backend in plain JS.

Also trains the above-normal-month logistic classifier (unchanged) used for the
"احتمال نشاط فوق الطبيعي" line.
"""
import csv, gzip, json, math, os
from datetime import date

import numpy as np
from sklearn.ensemble import ExtraTreesRegressor

BASE = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'data', 'firms')
RISK = os.path.join(BASE, '..', 'risk_model.json')

def load_events():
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

def months_between(a, b):
    out = []; y, m = a
    while (y, m) <= b:
        out.append((y, m)); m += 1
        if m > 12: y, m = y + 1, 1
    return out

def main():
    risk = json.load(open(RISK))
    bounds = dict(risk['regionBounds'])
    for gov, members in risk['regionGroups'].items():
        if gov not in bounds:
            bs = [bounds[m] for m in members if m in bounds]
            bounds[gov] = [min(b[0] for b in bs), max(b[1] for b in bs),
                           min(b[2] for b in bs), max(b[3] for b in bs)]
    events = load_events()
    regions = ['كل مصر'] + sorted(bounds.keys())
    region_idx = {r: i for i, r in enumerate(regions)}
    counts = {r: {} for r in regions}
    for lat, lon, acq in events:
        k = (acq.year, acq.month)
        counts['كل مصر'][k] = counts['كل مصر'].get(k, 0) + 1
        for r, (a0, a1, l0, l1) in bounds.items():
            if a0 <= lat < a1 and l0 <= lon < l1:
                counts[r][k] = counts[r].get(k, 0) + 1

    DATA_START, DATA_END = (2021, 12), (2026, 11)
    SPLIT = (2025, 12)
    SAMPLE_START = (2022, 12)
    sample_months = months_between(SAMPLE_START, DATA_END)

    def cget(r, y, m): return counts[r].get((y, m), 0)
    def prev(y, m, k):
        for _ in range(k):
            m -= 1
            if m < 1: y, m = y - 1, 12
        return y, m

    reg_mean = {}
    for r in regions:
        vals = [cget(r, y, m) for (y, m) in sample_months if (y, m) < SPLIT]
        reg_mean[r] = sum(vals) / len(vals)

    rows = []
    for r in regions:
        for (y, m) in sample_months:
            l1, l2, l3 = cget(r, *prev(y, m, 1)), cget(r, *prev(y, m, 2)), cget(r, *prev(y, m, 3))
            ly = cget(r, *prev(y, m, 12))
            t3 = (l1 + l2 + l3) / 3
            t12 = sum(cget(r, *prev(y, m, k)) for k in range(1, 13)) / 12
            rows.append((r, y, m, cget(r, y, m), dict(l1=l1, l2=l2, l3=l3, ly=ly, t3=t3, t12=t12)))

    train = [x for x in rows if (x[1], x[2]) < SPLIT]
    test = [x for x in rows if (x[1], x[2]) >= SPLIT]
    ytr = np.log1p([x[3] for x in train])

    # --- feature builders (must mirror server.js) ---
    def feat_tree(x):
        r, y, m, c, f = x
        return [m, y, math.log1p(f['l1']), math.log1p(f['l2']), math.log1p(f['l3']),
                math.log1p(f['ly']), math.log1p(f['t3']), math.log1p(f['t12']),
                math.log1p(reg_mean[r]), region_idx[r]]

    def feat_ridge(x):
        r, y, m, c, f = x
        base = [math.sin(2 * math.pi * m / 12), math.cos(2 * math.pi * m / 12), (y - 2021) + (m - 1) / 12,
                math.log1p(f['l1']), math.log1p(f['l2']), math.log1p(f['l3']), math.log1p(f['ly']),
                math.log1p(f['t3']), math.log1p(f['t12'])]
        month_oh = [1.0 if m == mm else 0.0 for mm in range(2, 13)]
        extra = [math.log1p(reg_mean[r]), math.log1p(f['ly']) - math.log1p(f['t12'])]
        region_oh = [0.0] * len(regions)
        region_oh[region_idx[r]] = 1.0
        return base + month_oh + extra + region_oh

    # --- KNN + Random Forest on log1p(count): the two models the user named ---
    from sklearn.ensemble import RandomForestRegressor
    from sklearn.neighbors import KNeighborsRegressor

    Xtr = np.asarray([feat_ridge(x) for x in train], float)
    mu = Xtr.mean(axis=0); sd = Xtr.std(axis=0); sd[sd < 1e-6] = 1e-6
    Xs = (Xtr - mu) / sd
    ytr = np.log1p([x[3] for x in train])

    K_NN = 12
    knn = KNeighborsRegressor(n_neighbors=K_NN, weights='distance', n_jobs=-1).fit(Xs, ytr)
    RF_N, RF_LEAF, RF_MF = 120, 5, 0.5
    rf = RandomForestRegressor(n_estimators=RF_N, min_samples_leaf=RF_LEAF, max_features=RF_MF,
                               n_jobs=-1, random_state=7).fit(Xs, ytr)

    # KNN artifact: the training matrix in the form the app rebuilds (9 numeric features
    # plus region and month; every other column is a deterministic function of those).
    knn_rows = []
    for (r, y, m, c, f) in train:
        knn_rows.append([region_idx[r], y, m, f['l1'], f['l2'], f['l3'], f['ly'],
                         round(float(f['t3']), 4), round(float(f['t12']), 4),
                         round(float(math.log1p(c)), 6)])
    knn_blob = gzip.compress(json.dumps({'k': K_NN, 'regions': regions,
                                         'mu': [round(float(v), 6) for v in mu],
                                         'sd': [round(float(v), 6) for v in sd],
                                         'regMean': [round(float(reg_mean[r]), 6) for r in regions],
                                         'rows': knn_rows}, separators=(',', ':'), ensure_ascii=False).encode(), 9)
    with open(os.path.join(BASE, 'forecast_knn.json.gz'), 'wb') as f:
        f.write(knn_blob)

    trees = []
    for t in rf.estimators_:
        tr_ = t.tree_
        trees.append({'f': [int(v) for v in tr_.feature], 't': [round(float(v), 4) for v in tr_.threshold],
                      'l': [int(v) for v in tr_.children_left], 'r': [int(v) for v in tr_.children_right],
                      'v': [round(float(v), 5) for v in tr_.value[:, 0, 0]]})
    forest_blob = gzip.compress(json.dumps({'featureOrder': ['sin_month', 'cos_month', 'year_trend',
                                                             'log_l1', 'log_l2', 'log_l3', 'log_ly',
                                                             'log_t3', 'log_t12', 'month_dummies',
                                                             'log_reg_mean', 'seasonal_dev', 'region_onehot'],
                                            'trees': trees}, separators=(',', ':')).encode(), 9)
    with open(os.path.join(BASE, 'forecast_forest.json.gz'), 'wb') as f:
        f.write(forest_blob)

    def knn_pred(rows_):
        X = (np.asarray([feat_ridge(x) for x in rows_], float) - mu) / sd
        return np.maximum(0.0, np.expm1(knn.predict(X)))

    def rf_pred(rows_):
        X = (np.asarray([feat_ridge(x) for x in rows_], float) - mu) / sd
        return np.maximum(0.0, np.expm1(rf.predict(X)))

    W_KNN = 0.7
    def blend(rows_):
        return W_KNN * knn_pred(rows_) + (1 - W_KNN) * rf_pred(rows_)

    yte = np.asarray([x[3] for x in test], float)

    def base_pred(rows_):
        out_ = []
        for r, y, m, c, f in rows_:
            vals = [cget(r, yy, m) for yy in range(SAMPLE_START[0], SPLIT[0]) if (yy, m) < SPLIT]
            out_.append(sum(vals) / len(vals) if vals else 0.0)
        return np.asarray(out_)

    def metrics(p):
        p = np.maximum(0.0, np.asarray(p))
        ss = float(np.sum((yte - yte.mean()) ** 2))
        return {'mae': round(float(np.mean(np.abs(p - yte))), 2),
                'rmse': round(float(np.sqrt(np.mean((p - yte) ** 2))), 2),
                'r2': round(1 - float(np.sum((p - yte) ** 2)) / ss, 4)}

    picker = ['كل مصر'] + sorted(risk['regionGroups'].keys())
    blend_test = blend(test)
    per_region = {}
    for r in picker:
        idx = [i for i, x in enumerate(test) if x[0] == r]
        if not idx: continue
        a = yte[idx]
        per_region[r] = {'model_mae': round(float(np.mean(np.abs(blend_test[idx] - a))), 1),
                         'baseline_mae': round(float(np.mean(np.abs(base_pred([test[i] for i in idx]) - a))), 1)}

    # --- above-normal classifier (unchanged features/logistic) ---
    def feat_cls(x):
        r, y, m, c, f = x
        return [math.sin(2 * math.pi * m / 12), math.cos(2 * math.pi * m / 12), (y - 2021) + (m - 1) / 12,
                math.log1p(f['l1']), math.log1p(f['l2']), math.log1p(f['l3']), math.log1p(f['ly']),
                math.log1p(f['t3']), math.log1p(f['t12'])]
    rmean = {}
    for r in regions:
        for m in range(1, 13):
            vals = [cget(r, yy, m) for yy in range(SAMPLE_START[0], SPLIT[0]) if (yy, m) < SPLIT]
            rmean[(r, m)] = sum(vals) / len(vals) if vals else 0.0
    def high(x): return 1 if x[3] > rmean[(x[0], x[2])] else 0
    Xc = np.asarray([feat_cls(x) for x in train], float)
    cmu = Xc.mean(axis=0); csd = Xc.std(axis=0); csd[csd < 1e-6] = 1e-6
    Xcs = (Xc - cmu) / csd
    yc = np.asarray([high(x) for x in train], float)
    cw = np.zeros(Xcs.shape[1]); cb = 0.0
    lr, l2, iters = 0.4, 1e-4, 600
    for it in range(iters):
        p = 1 / (1 + np.exp(-np.clip(cb + Xcs @ cw, -30, 30)))
        e = p - yc
        cw -= lr * (Xcs.T @ e / len(yc) + l2 * cw)
        cb -= lr * float(e.mean())
    def cls_prob(x):
        z = cb + float(((np.asarray(feat_cls(x)) - cmu) / csd) @ cw)
        return 1 / (1 + math.exp(-max(-30, min(30, z))))
    train_probs = [(cls_prob(x), high(x)) for x in train]
    best_th, best_f1 = 0.5, -1.0
    for th in [i / 100 for i in range(5, 96)]:
        tp = sum(1 for p, yv in train_probs if p >= th and yv); fp = sum(1 for p, yv in train_probs if p >= th and not yv)
        fn = sum(1 for p, yv in train_probs if p < th and yv)
        prec = tp / (tp + fp) if tp + fp else 0.0
        rec = tp / (tp + fn) if tp + fn else 0.0
        f1 = 2 * prec * rec / (prec + rec) if prec + rec else 0.0
        if f1 > best_f1: best_f1, best_th = f1, th

    def cls_metrics(pfn, th):
        ps = [(pfn(x), high(x)) for x in test]
        tp = sum(1 for p, yv in ps if p >= th and yv); fp = sum(1 for p, yv in ps if p >= th and not yv)
        fn = sum(1 for p, yv in ps if p < th and yv); tn = sum(1 for p, yv in ps if p < th and not yv)
        acc = (tp + tn) / len(ps)
        prec = tp / (tp + fp) if tp + fp else 0.0
        rec = tp / (tp + fn) if tp + fn else 0.0
        f1 = 2 * prec * rec / (prec + rec) if prec + rec else 0.0
        n1 = sum(yv for _, yv in ps); n0 = len(ps) - n1
        srt = sorted(ps, key=lambda t: t[0]); rs = sum(i + 1 for i, (p, yv) in enumerate(srt) if yv)
        auc = (rs - n1 * (n1 + 1) / 2) / (n1 * n0) if n1 and n0 else None
        return {'threshold': round(th, 2), 'accuracy': round(acc, 4), 'precision': round(prec, 4),
                'recall': round(rec, 4), 'f1': round(f1, 4), 'auc': round(auc, 4) if auc else None,
                'confusion': {'tp': tp, 'fp': fp, 'fn': fn, 'tn': tn}}
    def base_prob(x):
        ly = cget(x[0], *prev(x[1], x[2], 12))
        return 0.9 if ly > rmean[(x[0], x[2])] else 0.1

    # viz data (blend predictions on the test split)
    feat_names = ['sin_month', 'cos_month', 'year_trend', 'lag1', 'lag2', 'lag3',
                  'same_month_last_year', 'trailing3_mean', 'trailing12_mean']
    importance = sorted(zip(feat_names, [float(v) for v in rf.feature_importances_[:9]]), key=lambda t: -t[1])
    viz_series = {}
    for r in picker:
        sub = [x for x in test if x[0] == r]
        if not sub: continue
        idx = [i for i, x in enumerate(test) if x[0] == r]
        viz_series[r] = [{'ym': '%04d-%02d' % (x[1], x[2]), 'actual': x[3], 'predicted': round(float(blend_test[i]), 1)}
                         for x, i in zip(sub, idx)]

    hist_months = months_between(prev(DATA_END[0], DATA_END[1], 13), DATA_END)
    history = {r: {'%04d-%02d' % k: cget(r, *k) for k in hist_months} for r in regions}
    rmean_out = {'%s|%02d' % k: round(v, 3) for k, v in rmean.items()}

    out = {
        'type': 'knn+randomforest blend (log1p count)', 'version': 3,
        'trainedAt': date.today().isoformat(),
        'dataWindow': {'start': '%04d-%02d' % DATA_START, 'end': '%04d-%02d' % DATA_END},
        'split': {'train': '2022-12..2025-11', 'test': '%04d-%02d..%04d-%02d' % (SPLIT + DATA_END)},
        'samples': {'train': len(train), 'test': len(test)},
        'weights': {'knn': W_KNN, 'randomForest': round(1 - W_KNN, 2)},
        'knn': {'file': 'forecast_knn.json.gz', 'k': K_NN, 'nFeatures': int(Xs.shape[1]),
                'trainRows': len(knn_rows), 'bytes': len(knn_blob)},
        'forest': {'file': 'forecast_forest.json.gz', 'nEstimators': RF_N,
                   'minSamplesLeaf': RF_LEAF, 'maxFeatures': RF_MF, 'bytes': len(forest_blob)},
        'classifier': {'mu': [round(float(v), 6) for v in cmu], 'sd': [round(float(v), 6) for v in csd],
                       'coef': [round(float(v), 6) for v in cw], 'intercept': round(cb, 6)},
        'regionMeanCount': {r: round(reg_mean[r], 6) for r in regions},
        'regionMonthMean': rmean_out,
        'history': history,
        'regions': regions,
        'pickerRegions': picker,
        'viz': {'featureImportance': [[k, round(v, 4)] for k, v in importance], 'testSeries': viz_series},
        'metrics': {
            'regression': {'model': metrics(blend_test),
                           'baseline_same_month_avg': metrics(base_pred(test)),
                           'knnOnly': metrics(knn_pred(test)),
                           'randomForestOnly': metrics(rf_pred(test))},
            'classification_above_normal': {'model': cls_metrics(cls_prob, best_th), 'baseline_last_year': cls_metrics(base_prob, 0.5)},
            'per_region_test_mae': per_region,
        },
    }
    json.dump(out, open(os.path.join(BASE, 'forecast_model.json'), 'w'), ensure_ascii=False)
    print('train/test samples:', len(train), len(test))
    print('blend:', out['metrics']['regression']['model'])
    print('knn only:', out['metrics']['regression']['knnOnly'])
    print('random forest only:', out['metrics']['regression']['randomForestOnly'])
    print('baseline:', out['metrics']['regression']['baseline_same_month_avg'])
    print('classifier:', out['metrics']['classification_above_normal']['model'])
    print('knn artifact KB:', len(knn_blob) // 1024, ' forest artifact KB:', len(forest_blob) // 1024)
    losses = {k: v for k, v in per_region.items() if v['model_mae'] >= v['baseline_mae']}
    print('regions behind baseline:', len(losses), 'of', len(per_region))
    for k, v in losses.items(): print('  ', k, v)

if __name__ == '__main__':
    main()

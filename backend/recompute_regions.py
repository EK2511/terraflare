#!/usr/bin/env python3
"""Recompute named-region probabilities from the existing grid in data/risk_model.json
(same overlap method as train_risk.py; does not retrain)."""
import json, os
P = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'data', 'risk_model.json')
STEP = 0.25
EXTRA = {'وسط البلد': (30.03, 30.07, 31.22, 31.27), 'مدينة نصر': (30.04, 30.10, 31.30, 31.38)}
m = json.load(open(P))
for k, v in EXTRA.items(): m['regionBounds'][k] = list(v)
H = STEP / 2
for name, (a0, a1, l0, l1) in m['regionBounds'].items():
    ws = []
    for g in m['grid']:
        oa = max(0.0, min(a1, g['lat'] + H) - max(a0, g['lat'] - H)) * max(0.0, min(l1, g['lon'] + H) - max(l0, g['lon'] - H))
        if oa > 0: ws.append((g, oa))
    if not ws:
        m['regions'][name] = {'p30': None, 'level': 'منخفض', 'n30': 0, 'n1y': 0}; continue
    tw = sum(w for _, w in ws)
    p = sum(g['p30'] * w for g, w in ws) / tw
    level = 'مرتفع' if p >= 0.6 else ('متوسط' if p >= 0.3 else 'منخفض')
    m['regions'][name] = {'p30': round(p, 3), 'level': level, 'n30': sum(g['n30'] for g, _ in ws), 'n1y': sum(g['n1y'] for g, _ in ws), 'cells': len(ws), 'method': 'overlap'}
json.dump(m, open(P, 'w'), ensure_ascii=False)
for k, v in m['regions'].items(): print(k, v)

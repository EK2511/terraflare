# TerraFlare risk model plan (assigned 2026-12-01 23:49, user-approved real ML from FIRMS data)

## Data (ready)
- backend/data/firms/egypt_{modis,viirs_snpp,viirs_noaa20,viirs_noaa21}_archive.csv = 97,324 detections, 2025-12-01..2026-12-01 (trailing year; SNPP NRT lags to 2026-11-02).
- Cols VIIRS: lat,lon,bright_ti4,scan,track,acq_date,acq_time,satellite,instrument,confidence,version,bright_ti5,frp,daynight. MODIS similar (brightness,bright_t31,type).
- Dedupe across satellites (same cell+date), filter low confidence (VIIRS confidence 'low' out; MODIS < 30 out), type!=0 out for MODIS (exclude non-vegetation thermal).

## Model (pure stdlib Python, script backend/train_risk.py)
- Grid 0.25 deg over 24.5-36.5E/22-32N (48x40 cells). Target: P(>=1 detection in cell in next 30 days).
- Features per (cell, month-start): same-month count prior year (seasonality), trailing-90d count, trailing-30d count, neighbor-8 trailing-90d, month sin/cos, cell baseline rate.
- Logistic regression, hand-written batch gradient descent, L2. Standardize features. Deterministic seed.
- Time split: train 2025-12..2026-08, validate 2026-09..2026-12. Metrics: AUC, Brier, log-loss vs climatology baseline (cell-month empirical rate). Report both honestly.
- Output backend/data/risk_model.json: {generatedAt, grid:[{lat,lon,p30}], regions:{name:{p30,level,n30d,n1y}}, metrics:{...}, limits:[...]}.
- Region mapping: named areas from PDF (القاهرة الكبرى, حلوان, المعادي, التجمع, الإسكندرية, بورسعيد, المنيا, الأقصر, البحر الأحمر, الجيزة/الهرم, الفيوم, شبرا) via bbox per area; aggregate grid probabilities (area-weighted mean), level thresholds مرتفع/متوسط/منخفض from validated quantiles.

## Serving + app
- GET /api/risk/egypt (auth): returns risk_model.json content; 503 honest-unavailable when file missing.
- Flutter agency forecast screens + citizen stats: replace "غير متاح" with model outputs, label: "تقدير نموذج مدرّب على نشاط الحرائق التاريخي (VIIRS/MODIS) — ليس تحذيرًا رسميًا".
- Tests: endpoint test in phase_three_test.js (200 + shape), widget test for the label.

## Honest limits to state
- FIRMS thermal anomalies only: no weather, vegetation, land-use, human activity data.
- One year of data: seasonality estimated from a single cycle.
- Relative risk, not absolute probability of a damaging fire; detections include small/agricultural fires.
- SNPP feed lags ~1 month; NOAA-20/21 cover the full year.

## Status
- Data verified. Nothing else started. Next: write train_risk.py, run, check metrics, wire endpoint + screens, tests, AUDIT.md append, report.

// Phase three API test: node backend/phase_three_test.js
// Covers agency/admin migration endpoints: agency summary, incident coordination,
// resource fulfillment, agency report, admin role change + session invalidation,
// settings validation, local backups, and role isolation.
const { spawn } = require('child_process');
const path = require('path');
const os = require('os');
const fs = require('fs');
const assert = require('assert');
const DB = path.join(os.tmpdir(), 'tf-p3-' + Date.now() + '.json');
const BACKUP_DIR = path.join(os.tmpdir(), 'tf-p3-backups-' + Date.now());
const http = require('http');
const PORT = 8098, B = `http://localhost:${PORT}/api`;
const GEOPORT = 8109;
async function call(method, p, body, token) {
  const r = await fetch(B + p, { method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: 'Bearer ' + token } : {}) }, body: body ? JSON.stringify(body) : undefined });
  return { status: r.status, data: await r.json() };
}
(async () => {
  // Geocoder stub: Nominatim-shaped responses; lat 31.0 simulates a geocoder failure.
  const geoHits = [];
  const geo = http.createServer((req, res) => {
    const u = new URL(req.url, 'http://x');
    geoHits.push({ lat: u.searchParams.get('lat'), lon: u.searchParams.get('lon'), t: Date.now() });
    if (Number(u.searchParams.get('lat')) === 31.0) { res.writeHead(500); res.end('{}'); return; }
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ address: { city: 'برج العرب', state: 'الإسكندرية' } }));
  });
  await new Promise((r) => geo.listen(GEOPORT, r));
  const srv = spawn('node', [path.join(__dirname, 'server.js')], { env: { ...process.env, PORT, DB_FILE: DB, BACKUP_DIR, TF_REVERSE_GEOCODE_URL: `http://127.0.0.1:${GEOPORT}/reverse` }, stdio: 'ignore' });
  await new Promise((r) => setTimeout(r, 700));
  try {
    const login = async (email, password) => { const r = await call('POST', '/auth/login', { email, password }); assert.equal(r.status, 200, email); return r.data.token; };
    const admin = await login('admin@terraflare.app', 'Admin#1234');
    const officer = await login('officer@terraflare.app', 'Officer#1234');
    const agency = await login('agency@terraflare.app', 'Agency#1234');
    const ems = await login('ems@terraflare.app', 'Ems#1234');
    const citizen = await login('citizen@terraflare.app', 'Citizen#1234');

    // --- agency summary is scoped to agency/admin only ---
    let r = await call('GET', '/agency/summary', null, agency); assert.equal(r.status, 200); assert.ok(Number.isInteger(r.data.incidents));
    assert.equal((await call('GET', '/agency/summary', null, officer)).status, 403);
    assert.equal((await call('GET', '/agency/summary', null, citizen)).status, 403);
    assert.equal((await call('GET', '/agency/summary', null)).status, 401);

    // --- an incident to coordinate on ---
    r = await call('POST', '/incidents', { lat: 30.04, lon: 31.23, area: 'مدينة نصر', notes: 'حريق محدود' }, citizen); assert.equal(r.status, 201);
    const inc = r.data.incident.id;

    // manual report without coordinates: area alone is enough, lat/lon stay null
    r = await call('POST', '/incidents', { area: 'فيصل، شارع الملك', notes: 'دخان من عمارة' }, citizen);
    assert.equal(r.status, 201); assert.equal(r.data.incident.lat, null); assert.equal(r.data.incident.lon, null);
    const noCoord = r.data.incident.id;
    // forward forecast: monthly predictions from the trained model artifact
    r = await call('GET', '/firms/forecast', null, agency); assert.equal(r.status, 200);
    assert.ok(Number.isFinite(r.data.thisMonth.predicted) && Number.isFinite(r.data.nextMonth.predicted));
    assert.ok(r.data.thisMonth.predicted >= r.data.thisMonth.soFar);
    assert.ok(['rising','falling','stable'].includes(r.data.trend));
    assert.ok(r.data.basis && r.data.basis.years >= 2 && r.data.basis.method);
    assert.equal(r.data.region, 'كل مصر');
    assert.ok(Array.isArray(r.data.pickerRegions) && r.data.pickerRegions.length >= 20, 'picker lists كل مصر plus the governorates');
    // model metrics are the real held-out numbers from the artifact
    assert.ok(r.data.model && r.data.model.metrics && r.data.model.metrics.mae > 0 && r.data.model.metrics.r2 > 0.5);
    assert.ok(r.data.model.metrics.mae < r.data.model.baseline.mae, 'model beats the same-month historical average on held-out MAE');
    assert.ok(r.data.model.testWindow === '2025-12..2026-11');
    // per-region forecast: same shape, region echoed, numbers differ from the national series
    const cairo = await call('GET', '/firms/forecast?region=' + encodeURIComponent('القاهرة'), null, agency);
    assert.equal(cairo.status, 200); assert.equal(cairo.data.region, 'القاهرة');
    assert.ok(Number.isFinite(cairo.data.nextMonth.predicted) && cairo.data.nextMonth.predicted !== r.data.nextMonth.predicted);
    assert.ok(cairo.data.thisMonth.soFar <= r.data.thisMonth.soFar, 'regional soFar counts only that region');
    assert.ok(Array.isArray(cairo.data.history) && cairo.data.history.length === 6, 'recent actual months for the chart');
    assert.ok(cairo.data.nextMonth.probAbove >= 0 && cairo.data.nextMonth.probAbove <= 100);
    assert.equal((await call('GET', '/firms/forecast?region=' + encodeURIComponent('نوب'), null, agency)).status, 404, 'unknown region is rejected');

    // neither coordinates nor area is rejected
    assert.equal((await call('POST', '/incidents', { notes: 'x' }, citizen)).status, 400);
    // coordinate-free incident never breaks nearby/duplicate math
    r = await call('GET', `/incidents/${noCoord}`, null, officer); assert.equal(r.status, 200); assert.equal(r.data.nearby, 0);

    // coordination requires department + plan, and a real incident
    assert.equal((await call('POST', `/agency/incidents/${inc}/coordination`, { department: 'الحماية المدنية' }, agency)).status, 400);
    assert.equal((await call('POST', '/agency/incidents/INC-NOPE/coordination', { department: 'x', plan: 'y' }, agency)).status, 404);
    assert.equal((await call('POST', `/agency/incidents/${inc}/coordination`, { department: 'x', plan: 'y' }, officer)).status, 403);
    r = await call('POST', `/agency/incidents/${inc}/coordination`, { department: 'الحماية المدنية', plan: 'دعم بسيارتي إطفاء ونقطة تجمع في شارع عباس العقاد' }, agency);
    assert.equal(r.status, 201); assert.equal(r.data.coordination.incidentId, inc); const coId = r.data.coordination.id;

    // --- resource request lifecycle through to agency fulfillment ---
    r = await call('POST', '/incidents/' + inc + '/verify', { decision: 'confirm', severity: 'high', confidence: 90 }, officer); assert.equal(r.status, 200);
    r = await call('POST', `/incidents/${inc}/dispatch`, { kind: 'ems', note: 'راجع المستشفى الأقرب' }, officer); assert.equal(r.status, 201); const disp = r.data.dispatch.id;
    assert.equal(r.data.dispatch.officerNote, 'راجع المستشفى الأقرب');

    // --- dispatch cancel + report revision (officer-driven) ---
    r = await call('POST', `/incidents/${inc}/dispatch`, { kind: 'firefighter' }, officer); assert.equal(r.status, 201); const disp2 = r.data.dispatch.id;
    assert.equal((await call('POST', `/dispatches/${disp2}/cancel`, {}, officer)).status, 400);
    assert.equal((await call('POST', `/dispatches/${disp2}/cancel`, { reason: 'خطأ في الإسناد' }, agency)).status, 403);
    r = await call('POST', `/dispatches/${disp2}/cancel`, { reason: 'خطأ في الإسناد' }, officer); assert.equal(r.status, 200); assert.equal(r.data.dispatch.status, 'cancelled');
    assert.equal((await call('POST', `/dispatches/${disp2}/cancel`, { reason: 'x' }, officer)).status, 409);
    r = await call('POST', `/incidents/${inc}/dispatch`, { kind: 'firefighter' }, officer); assert.equal(r.status, 201, 're-dispatch after cancel');
    const disp3 = r.data.dispatch.id;
    assert.equal((await call('POST', `/dispatches/${disp3}/report/revision`, { note: 'x' }, officer)).status, 409, 'revision needs a report');

    for (const s of ['accepted', 'enroute', 'arrived']) { r = await call('POST', `/dispatches/${disp}/status`, { status: s }, ems); assert.equal(r.status, 200, s); }
    r = await call('POST', `/dispatches/${disp}/resources`, { type: 'أكياس دم', quantity: 4, notes: 'احتياج ميداني' }, ems); assert.equal(r.status, 201);
    const resId = r.data.resource.id;
    // fulfillment is refused before the officer accepts
    assert.equal((await call('POST', `/agency/resources/${resId}/fulfill`, { notes: 'تم' }, agency)).status, 409);
    assert.equal((await call('POST', `/resources/${resId}/forward`, {}, agency)).status, 403);
    r = await call('POST', `/resources/${resId}/forward`, {}, officer); assert.equal(r.status, 200); assert.ok(r.data.resource.forwardedAt);
    assert.equal((await call('POST', `/resources/${resId}/forward`, {}, officer)).status, 409);
    r = await call('POST', `/resources/${resId}/decision`, { status: 'accepted', notes: 'موافق' }, officer); assert.equal(r.status, 200);
    // agency cannot make the officer's decision, officer cannot fulfill
    assert.equal((await call('POST', `/resources/${resId}/decision`, { status: 'declined' }, agency)).status, 409);
    assert.equal((await call('POST', `/agency/resources/${resId}/fulfill`, { notes: 'تم' }, officer)).status, 403);
    assert.equal((await call('POST', `/agency/resources/${resId}/fulfill`, {}, agency)).status, 400);
    r = await call('POST', `/agency/resources/${resId}/fulfill`, { notes: 'تم صرف 4 أكياس من مخزون الجهة' }, agency);
    assert.equal(r.status, 200); assert.equal(r.data.resource.status, 'fulfilled'); assert.ok(r.data.resource.fulfilledAt);
    // double fulfillment is a conflict, and the request still cannot be re-decided
    assert.equal((await call('POST', `/agency/resources/${resId}/fulfill`, { notes: 'مرة أخرى' }, agency)).status, 409);
    assert.equal((await call('POST', `/resources/${resId}/decision`, { status: 'accepted' }, officer)).status, 409);

    // --- agency report reflects the real records ---
    r = await call('GET', '/agency/report', null, agency); assert.equal(r.status, 200);
    assert.ok(r.data.resources >= 1);
    assert.ok(r.data.coordination.some((c) => c.id === coId));
    assert.equal((await call('GET', '/agency/report', null, citizen)).status, 403);

    // --- report revision happy path: closed dispatch with a real report ---
    r = await call('POST', '/incidents', { lat: 30.05, lon: 31.24, area: 'حلوان', notes: 'دخان' }, citizen); assert.equal(r.status, 201);
    const inc2 = r.data.incident.id;
    r = await call('POST', '/incidents/' + inc2 + '/verify', { decision: 'confirm', severity: 'medium', confidence: 80 }, officer); assert.equal(r.status, 200);
    r = await call('POST', `/incidents/${inc2}/dispatch`, { kind: 'ems' }, officer); assert.equal(r.status, 201); const dispR = r.data.dispatch.id
    for (const s of ['accepted', 'enroute', 'arrived']) { await call('POST', `/dispatches/${dispR}/status`, { status: s }, ems); }
    r = await call('POST', `/dispatches/${dispR}/status`, { status: 'closed', notes: 'تم', report: { outcome: 'علاج بالموقع', summary: 'استجابة كاملة' } }, ems); assert.equal(r.status, 200, 'close with report');
    assert.equal((await call('POST', `/dispatches/${dispR}/report/revision`, {}, officer)).status, 400, 'revision note required');
    r = await call('POST', `/dispatches/${dispR}/report/revision`, { note: 'محتاج تفاصيل أكتر في ملخص الاستجابة' }, officer); assert.equal(r.status, 200);
    assert.equal(r.data.dispatch.reportRevision.note, 'محتاج تفاصيل أكتر في ملخص الاستجابة');
    r = await call('GET', '/notifications', null, ems); assert.ok(r.data.notifications.some((n) => n.title === 'الضابط طلب تعديل التقرير'), 'revision notification');

    // --- agency registration request stores organization and position, requires an organization ---
    r = await call('POST', '/auth/register', { email: 'org-x@gov.eg', password: 'Passw0rd!', name: 'مندوب', role: 'agency', position: 'ممثل' }); assert.equal(r.status, 400);
    r = await call('POST', '/auth/register', { email: 'org-y@gov.eg', password: 'Passw0rd!', name: 'مندوب', role: 'agency', organization: 'الحماية المدنية', position: 'ممثل' });
    assert.equal(r.status, 201); assert.equal(r.data.pending, true); assert.equal(r.data.user.organization, 'الحماية المدنية'); assert.equal(r.data.user.position, 'ممثل');
    assert.equal((await call('POST', '/auth/login', { email: 'org-y@gov.eg', password: 'Passw0rd!' })).status, 403);

    // --- close account: status closed, login refused with the closed message ---
    { const ur = await call('GET', '/admin/users', null, admin); const t = ur.data.users.find((x) => x.email === 'org-y@gov.eg');
      r = await call('POST', '/admin/users/' + t.id + '/decision', { decision: 'approve' }, admin); assert.equal(r.status, 200);
      r = await call('POST', '/auth/login', { email: 'org-y@gov.eg', password: 'Passw0rd!' }); assert.equal(r.status, 200); assert.ok(r.data.user.lastLoginAt);
      r = await call('POST', '/admin/users/' + t.id + '/decision', { decision: 'close' }, admin); assert.equal(r.status, 200); assert.equal(r.data.user.status, 'closed');
      r = await call('POST', '/auth/login', { email: 'org-y@gov.eg', password: 'Passw0rd!' }); assert.equal(r.status, 403); }

    // --- admin role change: guards, effect, and session invalidation ---
    r = await call('POST', '/auth/register', { email: 'p3-move@x.com', password: 'Passw0rd!', name: 'حساب نقل', role: 'firefighter' }); assert.equal(r.status, 201);
    const moveId = r.data.user.id;
    assert.equal((await call('POST', '/auth/login', { email: 'p3-move@x.com', password: 'Passw0rd!' })).status, 403, 'new team account waits for approval');
    assert.equal((await call('POST', `/admin/users/${moveId}/decision`, { decision: 'approve' }, admin)).status, 200);
    const moveTok = (await call('POST', '/auth/login', { email: 'p3-move@x.com', password: 'Passw0rd!' })).data.token;
    assert.ok(moveTok);
    assert.equal((await call('PUT', `/admin/users/${moveId}/role`, { role: 'officer' }, officer)).status, 403);
    assert.equal((await call('PUT', `/admin/users/${moveId}/role`, { role: 'mayor' }, admin)).status, 400);
    r = await call('GET', '/me', null, moveTok); assert.equal(r.status, 200); const adminId = (await call('GET', '/me', null, admin)).data.user.id;
    assert.equal((await call('PUT', `/admin/users/${adminId}/role`, { role: 'officer' }, admin)).status, 409);
    r = await call('PUT', `/admin/users/${moveId}/role`, { role: 'officer' }, admin); assert.equal(r.status, 200); assert.equal(r.data.user.role, 'officer');
    // the moved account's old session is dropped and the new role is what it logs in with
    assert.equal((await call('GET', '/me', null, moveTok)).status, 401);
    r = await call('POST', '/auth/login', { email: 'p3-move@x.com', password: 'Passw0rd!' }); assert.equal(r.status, 200); assert.equal(r.data.user.role, 'officer');

    // --- settings validation ---
    r = await call('PUT', '/admin/settings', { alertRadiusKm: 7 }, admin); assert.equal(r.status, 200); assert.equal(r.data.settings.alertRadiusKm, 7);
    assert.equal((await call('PUT', '/admin/settings', { alertRadiusKm: 'قريب' }, admin)).status, 400);
    assert.equal((await call('PUT', '/admin/settings', { confidenceHigh: 140 }, admin)).status, 400);
    assert.equal((await call('PUT', '/admin/settings', { riskThreshold: 150 }, admin)).status, 400);
    assert.equal((await call('PUT', '/admin/settings', { autoAlert: 'yes' }, admin)).status, 400);
    r = await call('PUT', '/admin/settings', { riskThreshold: 82, autoAlert: false, manualApproval: true }, admin); assert.equal(r.status, 200); assert.equal(r.data.settings.manualApproval, true); assert.equal(r.data.settings.autoAlert, false);
    assert.equal((await call('PUT', '/admin/settings', { confidenceLow: 95, confidenceMedium: 60, confidenceHigh: 80 }, admin)).status, 400);
    assert.equal((await call('PUT', '/admin/settings', { alertRadiusKm: 9 }, officer)).status, 403);
    r = await call('GET', '/admin/settings', null, officer); assert.equal(r.status, 200); assert.equal(r.data.settings.alertRadiusKm, 7);

    // --- local backups: create, list, and confirm the file is a real DB copy ---
    r = await call('GET', '/admin/backups', null, admin); assert.equal(r.status, 200); assert.equal(r.data.backups.length, 0);
    assert.equal((await call('POST', '/admin/backups', {}, officer)).status, 403);
    r = await call('POST', '/admin/backups', {}, admin); assert.equal(r.status, 201); const bname = r.data.name;
    assert.ok(/^backup-\d+\.json$/.test(bname));
    r = await call('GET', '/admin/backups', null, admin); assert.equal(r.data.backups.length, 1); assert.equal(r.data.backups[0].name, bname); assert.ok(r.data.backups[0].size > 100);
    const saved = JSON.parse(fs.readFileSync(path.join(BACKUP_DIR, bname), 'utf8'));
    assert.ok(Array.isArray(saved.users) && saved.users.length >= 6);
    assert.deepEqual(saved.sessions, {}, 'backup must not carry live sessions');

    // --- per-account permissions: stored, audited and enforced ---
    r = await call('GET', '/admin/users', null, admin); const off = r.data.users.find((u) => u.email === 'officer@terraflare.app');
    assert.deepEqual(off.perms, { reviewReports: true, confirmIncidents: true, manageDispatch: true });
    assert.equal((await call('PUT', `/admin/users/${off.id}/permissions`, { reviewReports: true, confirmIncidents: false, manageDispatch: true }, officer)).status, 403);
    const citU = r.data.users.find((u) => u.role === 'citizen');
    assert.equal((await call('PUT', `/admin/users/${citU.id}/permissions`, { reviewReports: true, confirmIncidents: true, manageDispatch: true }, admin)).status, 409);
    assert.equal((await call('PUT', `/admin/users/${off.id}/permissions`, { reviewReports: true, confirmIncidents: 'x', manageDispatch: true }, admin)).status, 400);
    assert.equal((await call('PUT', `/admin/users/${off.id}/permissions`, { reviewReports: true, confirmIncidents: false, manageDispatch: true }, admin)).status, 200);
    const inc0 = (await call('GET', '/incidents', null, officer)).data.incidents[0];
    assert.equal((await call('POST', `/incidents/${inc0.id}/verify`, { decision: 'confirm' }, officer)).status, 403);
    assert.equal((await call('PUT', `/admin/users/${off.id}/permissions`, { reviewReports: true, confirmIncidents: true, manageDispatch: true }, admin)).status, 200);
    // --- regions: GeoJSON boundary validated ---
    assert.equal((await call('POST', '/admin/regions', { name: 'منطقة بلا حدود صالحة', geojson: { type: 'Point', coordinates: [1, 2] } }, admin)).status, 400);
    r = await call('POST', '/admin/regions', { name: 'منطقة اختبار', geojson: { type: 'Polygon', coordinates: [[[31, 30], [31.1, 30], [31.1, 30.1], [31, 30]]] } }, admin); assert.equal(r.status, 201); assert.equal(r.data.region.geojson.coordinates[0].length, 4);

    // --- settings whitelist + satellite parameters + real local-archive connection test ---
    assert.equal((await call('PUT', '/admin/settings', { isAdmin: true }, admin)).status, 400);
    assert.equal((await call('PUT', '/admin/settings', { satTimeoutSec: 1 }, admin)).status, 400);
    assert.equal((await call('PUT', '/admin/settings', { satTimeoutSec: 45, satDefaultDays: 5, satMinConfidence: 70 }, admin)).status, 200);
    r = await call('POST', '/admin/satellite/test', {}, admin); assert.equal(r.status, 200); assert.equal(r.data.ok, true); assert.ok(/FIRMS/.test(r.data.message));
    assert.equal((await call('POST', '/admin/satellite/test', {}, officer)).status, 403);
    r = await call('GET', '/officer/prefs', null, officer); assert.equal(r.status, 200); assert.equal(r.data.prefs.resources, true);
    r = await call('POST', '/officer/prefs', { prefs: { resources: false } }, officer); assert.equal(r.status, 200); assert.equal(r.data.prefs.resources, false);
    assert.equal((await call('GET', '/officer/prefs', null, agency)).status, 403);
    r = await call('GET', '/notifications', null, officer); assert.ok(!r.data.notifications.some((n) => /موارد/.test(n.title)), 'resource notifications hidden when toggled off');
    assert.equal((await call('POST', '/dispatches/D-none/resend', {}, officer)).status, 404);
    assert.equal((await call('POST', '/dispatches/D-none/resend', {}, agency)).status, 403);
    // --- audit trail records every phase-three write ---
    r = await call('GET', '/admin/audit', null, admin); assert.equal(r.status, 200);
    const acts = r.data.audit.map((a) => a.action);
    for (const a of ['agency.coordinate', 'resource.fulfill', 'user.role', 'settings.update', 'backup.create', 'user.perms', 'region.create', 'resource.forward', 'officer.prefs']) assert.ok(acts.includes(a), 'missing audit action ' + a);

    // --- FIRMS Egypt endpoint: real NASA data, any authenticated role ---
    r = await call('GET', '/firms/egypt?window=24h', null, citizen); assert.equal(r.status, 200);
    assert.ok(Array.isArray(r.data.points) && r.data.points.length > 0, 'firms points');
    assert.ok(r.data.points.every((p) => p.lat >= 22 && p.lat <= 32 && p.lon >= 24.5 && p.lon <= 36.5), 'firms bbox');
    r = await call('GET', '/firms/egypt?window=7d', null, officer); assert.equal(r.status, 200); assert.ok(r.data.total >= 0);
    assert.equal((await call('GET', '/firms/egypt', null)).status, 401);

    // --- risk model endpoint: trained FIRMS model, any authenticated role ---
    r = await call('GET', '/risk/egypt', null, citizen); assert.equal(r.status, 200);
    assert.ok(r.data.regions && typeof r.data.regions === 'object', 'risk regions');
    assert.ok(Array.isArray(r.data.grid) && r.data.grid.length > 0, 'risk grid');
    assert.ok(r.data.grid.every((g) => typeof g.p30 === 'number' && g.p30 >= 0 && g.p30 <= 1), 'p30 range');
    assert.ok(r.data.metrics && r.data.metrics.validation && typeof r.data.metrics.validation.auc === 'number', 'risk metrics');
    assert.equal((await call('GET', '/risk/egypt', null)).status, 401);
    // 503 when the model artifact is missing
    const srv2 = spawn('node', [path.join(__dirname, 'server.js')], { env: { ...process.env, PORT: PORT + 1, DB_FILE: DB, BACKUP_DIR, RISK_MODEL_PATH: '/nonexistent/risk_model.json' }, stdio: 'ignore' });
    await new Promise((r2) => setTimeout(r2, 700));
    try {
      const r3 = await fetch(`http://localhost:${PORT + 1}/api/risk/egypt`, { headers: { Authorization: 'Bearer ' + citizen } });
      assert.equal(r3.status, 503, 'risk 503 without model');
      assert.ok((await r3.json()).error.includes('غير متاح'));
    } finally { srv2.kill(); }

    // --- resource registry: real roster, dispatch draws from it ---
    r = await call('GET', '/agency/registry', null, agency); assert.equal(r.status, 200);
    assert.equal(r.data.totals.vehicles, 20); assert.equal(r.data.totals.personnel, 72); assert.equal(r.data.totals.supportUnits, 10);
    assert.ok(r.data.totals.vehiclesInUse >= 5, 'demo allocations counted: ' + r.data.totals.vehiclesInUse);
    assert.equal(r.data.totals.supportUnitsCommitted, 3, 'demo: 3 خزانات مياه accepted');
    const base = r.data.totals;
    assert.equal((await call('GET', '/agency/registry', null, officer)).status, 200);
    assert.equal((await call('GET', '/agency/registry', null, citizen)).status, 403);
    assert.equal((await call('GET', '/agency/registry', null)).status, 401);
    r = await call('POST', '/incidents', { lat: 30.06, lon: 31.25, area: 'حلوان', notes: '' }, citizen); const incR = r.data.incident.id;
    await call('POST', `/incidents/${incR}/verify`, { decision: 'confirm', severity: 'high' }, officer);
    r = await call('POST', `/incidents/${incR}/dispatch`, { kind: 'fire' }, officer); assert.equal(r.status, 201); const dispRg = r.data.dispatch.id
    r = await call('GET', '/agency/registry', null, agency); assert.equal(r.data.totals.vehiclesInUse, base.vehiclesInUse + 1, 'dispatch draws a vehicle');
    assert.equal(r.data.totals.personnelDeployed, base.personnelDeployed + 4, 'dispatch draws a 4-person crew');
    r = await call('POST', `/dispatches/${dispRg}/cancel`, { reason: 'انتهى' }, officer); assert.equal(r.status, 200);
    r = await call('GET', '/agency/registry', null, agency); assert.equal(r.data.totals.vehiclesInUse, base.vehiclesInUse, 'cancel releases the vehicle');
    // deplete the fire fleet: remaining = 12 - current in use; the next dispatch after that must 409
    const fireSt = r.data.stations.find((s) => s.kind === 'firefighter');
    const remaining = fireSt.vehicles.total - fireSt.vehicles.inUse;
    for (let k = 0; k < remaining; k++) {
      const ir = await call('POST', '/incidents', { lat: 30.1 + k * 0.01, lon: 31.3, area: 'منطقة ' + k, notes: '' }, citizen);
      await call('POST', `/incidents/${ir.data.incident.id}/verify`, { decision: 'confirm', severity: 'medium' }, officer);
      const dr = await call('POST', `/incidents/${ir.data.incident.id}/dispatch`, { kind: 'fire' }, officer); assert.equal(dr.status, 201, 'dispatch ' + k);
    }
    const ir8 = await call('POST', '/incidents', { lat: 30.2, lon: 31.3, area: 'منطقة زيادة', notes: '' }, citizen);
    await call('POST', `/incidents/${ir8.data.incident.id}/verify`, { decision: 'confirm', severity: 'medium' }, officer);
    assert.equal((await call('POST', `/incidents/${ir8.data.incident.id}/dispatch`, { kind: 'fire' }, officer)).status, 409, 'fleet depleted');

    // --- area analysis series: real FIRMS counts per region ---
    r = await call('GET', '/firms/series', null, citizen); assert.equal(r.status, 200); assert.ok(r.data.regions.includes('المعادي'));
    r = await call('GET', '/firms/series?region=المعادي&days=30', null, citizen); assert.equal(r.status, 200);
    assert.equal(r.data.daily.length, 30); assert.equal(r.data.region, 'المعادي');
    assert.equal(r.data.total, r.data.daily.reduce((a, x) => a + x.count, 0), 'total matches daily sum');
    assert.ok(r.data.weekly.length >= 4 && r.data.avgPerDay >= 0);
    assert.ok(r.data.forecast && typeof r.data.forecast.p30 === 'number' && r.data.forecast.p30 < 1, 'المعادي inherits the area-weighted probability of the overlapping cells (capped below 100 in the UI)');
    r = await call('GET', '/firms/series?region=حلوان&days=30', null, citizen); assert.equal(r.status, 200);
    assert.ok(r.data.forecast && typeof r.data.forecast.p30 === 'number', 'model forecast attached');
    assert.ok('deltaPct' in r.data.thisMonth && 'deltaPct' in r.data.lastMonth);
    r = await call('GET', '/firms/series?region=القاهرة&days=30', null, citizen); assert.equal(r.status, 200, 'القاهرة is now a governorate region'); assert.ok(r.data.forecast && typeof r.data.forecast.p30 === 'number');
    assert.equal((await call('GET', '/firms/series?region=منطقة غير موجودة&days=30', null, citizen)).status, 404);
    assert.ok(Array.isArray((await call('GET', '/firms/series', null, citizen)).data.regions) && Object.keys((await call('GET', '/firms/series', null, citizen)).data.groups).length === 27, '27 governorates grouped');
    assert.equal((await call('GET', '/firms/series?region=المعادي&days=45', null, citizen)).data.days, 30, 'invalid days falls back to 30');
    assert.equal((await call('GET', '/firms/series?region=المعادي', null)).status, 401);
    r = await call('POST', '/analysis', { region: 'المعادي', days: 30 }, citizen); assert.equal(r.status, 201); assert.equal(r.data.analysis.status, 'done');
    assert.equal((await call('POST', '/analysis', { region: 'منطقة غير موجودة', days: 30 }, citizen)).status, 400);
    r = await call('GET', '/analysis/mine', null, citizen); assert.equal(r.status, 200); assert.ok(r.data.analyses.length >= 1);
    assert.equal((await call('POST', '/analysis', { region: 'المعادي', days: 30 }, officer)).status, 403, 'analysis requests are citizen-only');

    // --- self delete: needs the right password, then the account and its sessions are gone ---
    const moveTok2 = (await call('POST', '/auth/login', { email: 'p3-move@x.com', password: 'Passw0rd!' })).data.token;
    assert.equal((await call('POST', '/me/delete', { current: 'wrong' }, moveTok2)).status, 403, 'delete needs password');
    assert.equal((await call('POST', '/me/delete', { current: 'Passw0rd!' }, moveTok2)).status, 200);
    assert.equal((await call('GET', '/me', null, moveTok2)).status, 401, 'session gone after delete');
    assert.equal((await call('POST', '/auth/login', { email: 'p3-move@x.com', password: 'Passw0rd!' })).status, 401, 'login gone after delete');
    // --- push tokens: register / dedupe / delete ---
    const longTok = 'fcm-device-token-' + 'x'.repeat(120);
    assert.equal((await call('POST', '/me/push-token', { token: 'short' }, citizen)).status, 400);
    r = await call('POST', '/me/push-token', { token: longTok, platform: 'android' }, citizen); assert.equal(r.status, 200);
    r = await call('POST', '/me/push-token', { token: longTok, platform: 'android' }, citizen); assert.equal(r.status, 200, 're-register dedupe');
    r = await call('GET', '/me', null, citizen); assert.equal(r.status, 200);
    r = await call('DELETE', '/me/push-token', { token: longTok }, citizen); assert.equal(r.status, 200);

    // --- requirements estimator: fixed rules over type/severity/area risk (not ML) ---
    const reqRules = require('./requirements_rules.js');
    assert.deepEqual(reqRules.estimateRequirements({ type: 'حريق مخلفات', severity: 'medium', riskLevel: null }),
      [{ type: 'خزانات مياه', quantity: 1 }, { type: 'إغلاق طرق ودعم لوجستي', quantity: 1 }], 'pure rules: waste fire, medium, no risk');
    assert.deepEqual(reqRules.estimateRequirements({ type: 'حريق غابات', severity: 'critical', riskLevel: 'high' }),
      [{ type: 'مركبات إطفاء إضافية', quantity: 2 }, { type: 'خزانات مياه', quantity: 3 }, { type: 'معدات تنفس وإنقاذ', quantity: 2 }], 'pure rules: forest, critical doubles, high risk adds water');
    assert.equal(reqRules.riskLevelFromP30(0.907), 'high'); assert.equal(reqRules.riskLevelFromP30(0.5), 'medium');
    assert.equal(reqRules.riskLevelFromP30(0.1), 'low'); assert.equal(reqRules.riskLevelFromP30(null), null);
    // inc is مدينة نصر (region p30 1.0 -> high risk), verified severity high, type حريق
    r = await call('GET', `/agency/incidents/${inc}/requirements-estimate`, null, agency); assert.equal(r.status, 200);
    assert.equal(r.data.estimate.rules, 'v1-fixed-rules');
    assert.equal(r.data.estimate.basis.severity, 'high'); assert.equal(r.data.estimate.basis.riskLevel, 'high');
    assert.equal(r.data.estimate.basis.riskSource, 'region:مدينة نصر');
    const qty = Object.fromEntries(r.data.estimate.items.map((x) => [x.type, x.quantity]));
    assert.equal(qty['مركبات إطفاء إضافية'], 2); assert.equal(qty['وحدة إسعاف'], 2); assert.equal(qty['خزانات مياه'], 1);
    // role isolation + unknown incident + area with no model match stays honest
    assert.equal((await call('GET', `/agency/incidents/${inc}/requirements-estimate`, null, citizen)).status, 403);
    assert.equal((await call('GET', `/agency/incidents/${inc}/requirements-estimate`, null)).status, 401);
    assert.equal((await call('GET', '/agency/incidents/INC-NOPE/requirements-estimate', null, agency)).status, 404);
    const irFar = await call('POST', '/incidents', { lat: 25.0, lon: 25.0, area: 'منطقة غير مغطاة', notes: '' }, citizen);
    r = await call('GET', `/agency/incidents/${irFar.data.incident.id}/requirements-estimate`, null, agency); assert.equal(r.status, 200);
    assert.equal(r.data.estimate.basis.riskLevel, null, 'no model match -> no invented risk');
    assert.equal(r.data.estimate.basis.riskSource, 'no-match');
    assert.ok(!r.data.estimate.items.some((x) => x.type === 'خزانات مياه'), 'no risk-based water without risk');

    r = await call('GET', '/places/nearest?lat=29.9602&lon=31.2569', null, citizen); assert.equal(r.status, 200); assert.equal(r.data.place.name, 'المعادي، القاهرة');
    r = await call('GET', '/places/nearest?lat=31.2&lon=29.9', null, citizen); assert.equal(r.status, 200); assert.equal(r.data.place.name, 'برج العرب، الإسكندرية', 'far from coverage: reverse-geocoded real name'); assert.equal(r.data.place.geocoded, true);
    r = await call('GET', '/places/nearest?lat=31.0&lon=29.0', null, citizen); assert.equal(r.status, 200); assert.equal(r.data.place, null, 'geocoder failure -> no invented name');
    // privacy: the outgoing geocode request carries ~100m-rounded coordinates only
    geoHits.length = 0;
    r = await call('GET', '/places/nearest?lat=26.234567&lon=29.876543', null, citizen); assert.equal(r.status, 200); assert.ok(r.data.place && r.data.place.geocoded);
    assert.equal(geoHits.length, 1, 'one geocode call');
    assert.equal(geoHits[0].lat, '26.235', 'outgoing lat rounded to 3 decimals'); assert.equal(geoHits[0].lon, '29.877', 'outgoing lon rounded to 3 decimals');
    // usage policy: the shared limiter serializes geocode calls at >= ~1s intervals
    geoHits.length = 0;
    const [p1, p2, p3] = await Promise.all([
      call('GET', '/places/nearest?lat=26.111111&lon=28.111111', null, citizen),
      call('GET', '/places/nearest?lat=26.122222&lon=28.122222', null, citizen),
      call('GET', '/places/nearest?lat=26.133333&lon=28.133333', null, citizen),
    ]);
    assert.ok(p1.data.place && p2.data.place && p3.data.place, 'all three geocoded');
    assert.equal(geoHits.length, 3, 'three geocode calls reached the stub');
    for (let i = 1; i < geoHits.length; i++) assert.ok(geoHits[i].t - geoHits[i - 1].t >= 950, 'geocode calls >= ~1s apart: ' + (geoHits[i].t - geoHits[i - 1].t));
    assert.equal((await call('GET', '/places/nearest?lat=abc&lon=1', null, citizen)).status, 400);
    // input hardening: async handler errors must not crash the server, text fields are typed and capped
    assert.equal((await call('POST', '/auth/otp', {}, null)).status, 400);
    assert.equal((await call('GET', '/health', null, null)).status, 200, 'server survives a failing async route');
    assert.equal((await call('POST', '/incidents', { lat: 30, lon: 31, area: { a: 1 }, type: 5 }, citizen)).status, 400);
    assert.equal((await call('POST', '/incidents', { lat: 30, lon: 31, area: 'x'.repeat(5000) }, citizen)).status, 400);
    assert.equal((await call('POST', '/areas', { name: { a: 1 } }, citizen)).status, 400);
    assert.equal((await call('PUT', '/me', { name: 'x'.repeat(500) }, citizen)).status, 400);

    console.log('PHASE THREE API TESTS PASSED: agency summary/coordination/fulfillment/report, role change + session drop, settings validation, backups, audit, firms egypt, push tokens, requirements estimator rules');
  } catch (e) { console.error('FAIL', e); process.exitCode = 1; }
  srv.kill(); geo.close(); try { fs.unlinkSync(DB); } catch (_) {}
  try { fs.rmSync(BACKUP_DIR, { recursive: true, force: true }); } catch (_) {}
})();

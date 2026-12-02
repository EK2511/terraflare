// End-to-end API test: node backend/test.js
const { spawn } = require('child_process');
const path = require('path');
const os = require('os');
const fs = require('fs');
const assert = require('assert');
const DB = path.join(os.tmpdir(), 'tf-test-' + Date.now() + '.json');
const PORT = 8099, B = `http://localhost:${PORT}/api`;
async function call(method, p, body, token) {
  const r = await fetch(B + p, { method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: 'Bearer ' + token } : {}) }, body: body ? JSON.stringify(body) : undefined });
  return { status: r.status, data: await r.json() };
}
(async () => {
  const srv = spawn('node', [path.join(__dirname, 'server.js')], { env: { ...process.env, PORT, DB_FILE: DB }, stdio: 'ignore' });
  await new Promise((r) => setTimeout(r, 700));
  try {
    let r = await call('POST', '/auth/login', { email: 'admin@terraflare.app', password: 'Admin#1234' });
    assert.equal(r.status, 200); const admin = r.data.token;
    r = await call('POST', '/auth/login', { email: 'officer@terraflare.app', password: 'Officer#1234' }); const officer = r.data.token;
    r = await call('POST', '/auth/login', { email: 'citizen@terraflare.app', password: 'Citizen#1234' }); const citizen = r.data.token;
    r = await call('POST', '/auth/login', { identifier: '010 1234 4821', password: 'Citizen#1234' }); assert.equal(r.status, 200);
    r = await call('POST', '/auth/login', { email: 'admin@terraflare.app', password: 'wrong' }); assert.equal(r.status, 401);
    // new EMS team registers and waits for approval
    r = await call('POST', '/auth/register', { email: 'new-ems@x.com', password: 'Passw0rd!', name: 'إسعاف جديد', role: 'ems' });
    assert.equal(r.status, 201); assert.equal(r.data.pending, true); const newId = r.data.user.id;
    r = await call('POST', '/auth/login', { email: 'new-ems@x.com', password: 'Passw0rd!' }); assert.equal(r.status, 403);
    r = await call('POST', `/admin/users/${newId}/decision`, { decision: 'approve' }, citizen); assert.equal(r.status, 403);
    r = await call('POST', `/admin/users/${newId}/decision`, { decision: 'approve' }, admin); assert.equal(r.status, 200);
    r = await call('POST', '/auth/login', { email: 'new-ems@x.com', password: 'Passw0rd!' }); assert.equal(r.status, 200); const ems = r.data.token;
    // citizen reports, officer verifies and dispatches, EMS runs the dispatch
    r = await call('POST', '/incidents', { lat: 29.96, lon: 31.25, area: 'المعادي', notes: 'دخان' }, citizen); assert.equal(r.status, 201); const inc = r.data.incident.id;
    r = await call('POST', `/incidents/${inc}/dispatch`, { kind: 'ems' }, officer); assert.equal(r.status, 409);
    r = await call('POST', `/incidents/${inc}/verify`, { decision: 'confirm', severity: 'high', confidence: 85 }, officer); assert.equal(r.status, 200);
    r = await call('POST', `/incidents/${inc}/dispatch`, { kind: 'ems' }, officer); assert.equal(r.status, 201); const d = r.data.dispatch.id;
    r = await call('GET', '/dispatches', null, ems); assert.equal(r.data.dispatches.length, 2);
    for (const s of ['accepted', 'enroute', 'arrived']) { r = await call('POST', `/dispatches/${d}/status`, { status: s }, ems); assert.equal(r.status, 200, s); }
    // field update with photo attachment: a valid image is stored, a non-image is rejected
    const png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
    r = await call('POST', `/dispatches/${d}/updates`, { notes: 'إسعافات أولية', injured: 2, attachment: { name: 'p.png', data: png } }, ems); assert.equal(r.status, 200); assert.ok(r.data.update.attachment);
    r = await call('POST', `/dispatches/${d}/updates`, { notes: 'x', attachment: { name: 'x.txt', data: 'aGVsbG8=' } }, ems); assert.equal(r.status, 400);
    r = await call('POST', `/dispatches/${d}/status`, { status: 'closed' }, ems); assert.equal(r.status, 200, 'closed');
    r = await call('POST', `/dispatches/${d}/status`, { status: 'accepted' }, ems); assert.equal(r.status, 409);
    r = await call('GET', `/incidents/${inc}`, null, citizen); assert.equal(r.data.incident.status, 'controlled');
    r = await call('GET', '/notifications', null, citizen); assert.ok(r.data.notifications.length >= 2);
    r = await call('POST', '/alerts', { title: 'تحذير', body: 'دخان' }, officer); assert.equal(r.status, 201);
    r = await call('POST', '/alerts', { title: 'x' }, citizen); assert.equal(r.status, 403);
    r = await call('GET', '/admin/audit', null, admin); assert.ok(r.data.audit.length > 5);
    r = await call('GET', '/me', null); assert.equal(r.status, 401);
    // OTP: reset requires a verified code; team registration without password yields a temp one
    r = await call('POST', '/auth/reset', { identifier: 'citizen@terraflare.app', password: 'NewPass#99' }); assert.equal(r.status, 403);
    r = await call('POST', '/auth/otp', { identifier: 'citizen@terraflare.app' }); assert.equal(r.status, 200); const code = r.data.devCode;
    r = await call('POST', '/auth/otp/verify', { identifier: 'citizen@terraflare.app', code: '000000' }); assert.equal(r.status, 400);
    r = await call('POST', '/auth/otp/verify', { identifier: 'citizen@terraflare.app', code }); assert.equal(r.status, 200);
    r = await call('POST', '/auth/reset', { identifier: 'citizen@terraflare.app', password: 'NewPass#99' }); assert.equal(r.status, 200);
    r = await call('POST', '/auth/login', { identifier: 'citizen@terraflare.app', password: 'NewPass#99' }); assert.equal(r.status, 200);
    r = await call('POST', '/auth/login', { identifier: 'AO-2291', password: 'Officer#1234' }); assert.equal(r.status, 200);
    r = await call('POST', '/auth/register', { role: 'firefighter', email: 'u@t.eg', name: 'x' }); assert.equal(r.status, 201); assert.ok(r.data.tempPassword);
    console.log('ALL API TESTS PASSED');
  } catch (e) { console.error('FAIL', e); process.exitCode = 1; }
  srv.kill(); try { fs.unlinkSync(DB); } catch (_) {}
})();

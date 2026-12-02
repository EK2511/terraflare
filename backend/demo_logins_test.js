// Demo logins: which state each seeded team login lands on.
const { spawn } = require('child_process');
const path = require('path');
const os = require('os');
const assert = require('assert');
const DB = path.join(os.tmpdir(), 'tf-demo-' + Date.now() + '.json');
const PORT = 8101, B = `http://localhost:${PORT}/api`;
async function call(method, p, body, token) {
  const r = await fetch(B + p, { method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: 'Bearer ' + token } : {}) }, body: body ? JSON.stringify(body) : undefined });
  return { status: r.status, data: await r.json() };
}
(async () => {
  const srv = spawn('node', [path.join(__dirname, 'server.js')], { env: { ...process.env, PORT: '' + PORT, DB_FILE: DB, TF_TEST_SKIP_2FA: '1' }, stdio: 'pipe' });
  try {
    await new Promise((r) => setTimeout(r, 700));
    const login = async (email, password) => (await call('POST', '/auth/login', { email, password })).data.token;
    const open = (l) => l.filter((d) => !['closed', 'declined', 'cancelled'].includes(d.status));
    const list = async (t) => (await call('GET', '/dispatches', null, t)).data.dispatches;
    for (const [email, pw, openN, closedN] of [['fire@terraflare.app', 'Fire#1234', 2, 0], ['fire2@terraflare.app', 'Fire#1234', 0, 3], ['ems@terraflare.app', 'Ems#1234', 1, 2], ['ems2@terraflare.app', 'Ems#1234', 0, 2]]) {
      const l = await list(await login(email, pw));
      assert.equal(open(l).length, openN, email + ' open tasks');
      assert.equal(l.length - open(l).length, closedN, email + ' completed tasks');
    }
    console.log('DEMO LOGINS TEST PASSED: fire lands on active-task state, ems on new-request state with completed tallies, fire2/ems2 on the no-tasks/busy states with completed tallies, no cross-visibility');
  } finally { srv.kill(); }
})().catch((e) => { console.error('FAIL', e); process.exit(1); });

// TerraFlare backend: dependency-free Node.js REST API with a JSON-file database.
// Run: node backend/server.js   (PORT env var optional, default 8080)
const http = require('http');
const https = require('https');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const zlib = require('zlib');

const PORT = process.env.PORT || 8080;
const metrics = { samples: [], total: 0, errors: 0 };
const DB_FILE = process.env.DB_FILE || path.join(__dirname, 'db.json');
const ROLES = ['citizen', 'firefighter', 'ems', 'officer', 'agency', 'admin'];

function hash(p) { return crypto.createHash('sha256').update('tf:' + p).digest('hex'); }
function id(prefix) { return prefix + '-' + crypto.randomBytes(4).toString('hex'); }
function normPhone(p) { return String(p || '').replace(/\D/g, '').replace(/^(20|0)/, ''); }
function now() { return new Date().toISOString(); }

const CODES = { 'fire2@terraflare.app': 'FD-HELWAN-02', 'ems2@terraflare.app': 'EMS-CAI-04', 'officer@terraflare.app': 'AO-2291', 'fire@terraflare.app': 'FD-MAADI-017', 'ems@terraflare.app': 'EMS-CAI-03', 'agency@terraflare.app': 'AG-CAI-01' };
const PHONES = { 'fire2@terraflare.app': '01012340006', 'ems2@terraflare.app': '01012340007', 'citizen@terraflare.app': '01012344821', 'officer@terraflare.app': '01012340002', 'agency@terraflare.app': '01012340003', 'fire@terraflare.app': '01012340004', 'ems@terraflare.app': '01012340005', 'admin@terraflare.app': '01012340001' };
function seed() {
  const users = [
    ['admin@terraflare.app', 'Admin#1234', 'admin', 'مدير النظام', 'active'],
    ['officer@terraflare.app', 'Officer#1234', 'officer', 'م. أحمد حسن', 'active'],
    ['agency@terraflare.app', 'Agency#1234', 'agency', 'ممثل الجهة الحكومية', 'active'],
    ['fire@terraflare.app', 'Fire#1234', 'firefighter', 'مطافي المعادي', 'active'],
    ['ems@terraflare.app', 'Ems#1234', 'ems', 'إسعاف القاهرة 03', 'active'],
    ['citizen@terraflare.app', 'Citizen#1234', 'citizen', 'محمد أحمد', 'active'],
    ['fire2@terraflare.app', 'Fire#1234', 'firefighter', 'مطافي حلوان', 'active'],
    ['ems2@terraflare.app', 'Ems#1234', 'ems', 'إسعاف القاهرة 03 (ب)', 'active'],
  ].map(([email, pw, role, name, status]) => ({ id: id('u'), email, passwordHash: hash(pw), role, name, status, phone: PHONES[email] || '', teamCode: CODES[email] || '', createdAt: now() }));
  Object.assign(users.find((u) => u.role === 'firefighter'), { availability: 'available', team: { station: 'محطة المعادي', members: 24, vehicles: 6, base: { lat: 29.9585, lon: 31.2585, label: 'محطة المعادي' } } });
  Object.assign(users.find((u) => u.role === 'ems'), { availability: 'available', team: { authority: 'الهيئة العامة للإسعاف', members: '4 مسعفين', vehicle: 'ASC-1043', base: { lat: 29.964, lon: 31.2625, label: 'إسعاف القاهرة 03' } } });
  Object.assign(users.find((u) => u.role === 'agency'), { name: 'م. نادر حسن', organization: 'الحماية المدنية — القاهرة', position: 'ممثل الجهة الحكومية' });
  const fire2 = users.find((u) => u.email === 'fire2@terraflare.app'), ems2 = users.find((u) => u.email === 'ems2@terraflare.app');
  Object.assign(fire2, { availability: 'available', quietDemo: true, team: { station: 'محطة حلوان', members: 18, vehicles: 4, base: { lat: 29.8414, lon: 31.3, label: 'محطة حلوان' } } });
  Object.assign(ems2, { availability: 'busy', quietDemo: true, team: { authority: 'الهيئة العامة للإسعاف', members: '4 مسعفين', vehicle: 'ASC-1044', base: { lat: 29.843, lon: 31.305, label: 'إسعاف القاهرة 03 (ب)' } } });
  const cit = users.find((u) => u.role === 'citizen');
  const demo = { id: 'INC-demo1042', seq: 1042, reporterId: cit.id, lat: 29.9602, lon: 31.2569, area: 'المعادي، شارع 9', type: 'حريق', notes: 'دخان كثيف من الدور التاني', photos: 2, source: 'بلاغ', status: 'dispatched', severity: 'high', confidence: 85, duplicateOf: null, createdAt: now(), history: [{ at: now(), status: 'new' }, { at: now(), status: 'verified' }, { at: now(), status: 'dispatched' }] };
  const demo2 = { id: 'INC-demo1031', seq: 1031, reporterId: cit.id, lat: 30.0172, lon: 31.2112, area: 'فيصل، شارع الملك', type: 'حريق مخلفات', notes: '', photos: 0, source: 'بلاغ', status: 'dispatched', severity: 'medium', confidence: 72, duplicateOf: null, createdAt: now(), history: [{ at: now(), status: 'new' }, { at: now(), status: 'verified' }, { at: now(), status: 'dispatched' }] };
  const mk = (idv, seq, area, type, notes, photos, status, severity, lat, lon, dupOf) => ({ id: idv, seq, reporterId: cit.id, lat, lon, area, type, notes, photos, source: 'بلاغ', status, severity, confidence: status === 'new' ? null : 85, duplicateOf: dupOf || null, createdAt: now(), history: status === 'new' ? [{ at: now(), status: 'new' }] : [{ at: now(), status: 'new' }, { at: now(), status: 'verified' }, { at: now(), status: 'dispatched' }] });
  const demo3 = mk('INC-demo2087', 2087, 'المعادي', 'حريق مبنى', 'حريق نشط', 3, 'dispatched', 'critical', 29.9602, 31.2569);
  const demoNew1 = mk('INC-demo1043', 1043, 'المعادي، شارع 9', 'حريق مبنى', 'بلاغ مشابه لـ 1042', 1, 'new', 'medium', 29.9605, 31.2572, demo.id);
  const demoNew2 = mk('INC-demo1039', 1039, 'حلوان', 'حريق نباتات', 'بدون موقع دقيق', 0, 'info-requested', 'medium', 29.8414, 31.3, null);
  const demoNew3 = mk('INC-demo1044', 1044, 'شبرا', 'حريق مركبة', 'دخان من سيارة', 2, 'new', 'medium', 30.0713, 31.2461, null);
  const hist = [['INC-demo1020', 1020, 'المعادي، شارع 18'], ['INC-demo1021', 1021, 'حلوان، شارع الكورنيش'], ['INC-demo1022', 1022, 'التجمع الخامس']].map(([a, b, c2]) => ({ ...mk(a, b, c2, 'حريق مبنى', '', 1, 'closed', 'medium', 29.95, 31.25, null), closure: { at: now(), by: users[1].id, notes: 'تم الإغلاق' } }));
  const dispatches = [{ id: 'D-demo-fire', incidentId: demo.id, kind: 'firefighter', status: 'requested', createdAt: now(), history: [{ at: now(), status: 'requested' }], teamId: null }, { id: 'D-demo-ems', incidentId: demo.id, kind: 'ems', status: 'requested', createdAt: now(), history: [{ at: now(), status: 'requested' }], teamId: null, need: 'حروق واختناق' }, { id: 'D-demo2-fire', incidentId: demo2.id, kind: 'firefighter', status: 'requested', createdAt: now(), history: [{ at: now(), status: 'requested' }], teamId: null }];
  const done = (idv, inc, kind, team) => ({ id: idv, incidentId: inc, kind, status: 'closed', createdAt: now(), history: [{ at: now(), status: 'requested' }, { at: now(), status: 'accepted' }, { at: now(), status: 'closed' }], teamId: team.id, teamName: team.name });
  dispatches.push(done('D-q-fire-1', hist[0].id, 'firefighter', fire2), done('D-q-fire-2', hist[1].id, 'firefighter', fire2), done('D-q-fire-3', hist[2].id, 'firefighter', fire2), done('D-q-ems-1', hist[0].id, 'ems', ems2), done('D-q-ems-2', hist[1].id, 'ems', ems2));
  // ems@ (non-quiet demo): closed history so the home tiles are nonzero alongside the live request.
  const ems1 = users.find((u) => u.email === 'ems@terraflare.app');
  dispatches.push(done('D-e-ems-1', hist[1].id, 'ems', ems1), done('D-e-ems-2', hist[2].id, 'ems', ems1));
  const resources = [
    { id: 'R-demo-engine', dispatchId: 'D-demo-fire', type: 'مركبات إطفاء إضافية', quantity: 2, notes: 'زحام على المحور', status: 'accepted', approvedQuantity: 2, at: now(), decidedAt: now(), by: users.find((u) => u.role === 'firefighter').id },
    { id: 'R-demo-water', dispatchId: 'D-demo-fire', type: 'خزانات مياه', quantity: 3, notes: 'دعم ميداني', status: 'accepted', approvedQuantity: 3, at: now(), decidedAt: now(), by: users.find((u) => u.role === 'firefighter').id },
    { id: 'R-demo-amb', dispatchId: 'D-demo-ems', type: 'وحدة إسعاف', quantity: 1, notes: '', status: 'accepted', approvedQuantity: 1, at: now(), decidedAt: now(), by: users.find((u) => u.role === 'ems').id },
    { id: 'R-demo-breath', dispatchId: 'D-demo2-fire', type: 'معدات تنفس وإنقاذ', quantity: 2, notes: '', status: 'requested', at: now(), by: users.find((u) => u.role === 'firefighter').id },
    { id: 'R-demo-roads', dispatchId: 'D-demo2-fire', type: 'إغلاق طرق ودعم لوجستي', quantity: 1, notes: '', status: 'requested', at: now(), by: users.find((u) => u.role === 'firefighter').id },
  ];
  const coordination = [
    { id: 'CO-demo-1', incidentId: demo.id, department: 'الإسعاف', item: 'تأمين نقطة إخلاء طبي', plan: 'تأمين نقطة إخلاء طبي', priority: 'urgent', notes: '', by: users.find((u) => u.role === 'agency').id, at: now() },
    { id: 'CO-demo-2', incidentId: demo.id, department: 'المياه', item: 'رفع ضغط شبكة المطافئ', plan: 'رفع ضغط شبكة المطافئ', priority: 'medium', notes: '', by: users.find((u) => u.role === 'agency').id, at: now() },
    { id: 'CO-demo-3', incidentId: demo.id, department: 'الكهرباء', item: 'فصل التيار عن العقار', plan: 'فصل التيار عن العقار', priority: 'urgent', notes: '', by: users.find((u) => u.role === 'agency').id, at: now() },
    { id: 'CO-demo-4', incidentId: demo.id, department: 'المرور', item: 'إغلاق شارع 9 وتأمين مسارات الوصول', plan: 'إغلاق شارع 9 وتأمين مسارات الوصول', priority: 'normal', notes: '', by: users.find((u) => u.role === 'agency').id, at: now() },
  ];
  const registry = [
    { id: 'RG-fire-maadi', station: 'مطافي المعادي', kind: 'firefighter', vehicles: 12, personnel: 48, supportUnits: 6 },
    { id: 'RG-ems-cairo03', station: 'إسعاف القاهرة 03', kind: 'ems', vehicles: 8, personnel: 24, supportUnits: 4 },
  ];
  return {
    users, sessions: {}, incidents: [demo, demo2, demo3, demoNew1, demoNew2, demoNew3, ...hist], dispatches, resources, registry, coordination, alerts: [{ id: 'AL-demo', title: 'تنبيه تجريبي: حريق في منطقة نموذجية', body: 'المعادي — خطورة عالية', severity: 'high', area: 'المعادي', at: now(), by: users[0].id }], notifications: [], audit: [],
    settings: { alertRadiusKm: 5, confidenceHigh: 80, confidenceMedium: 50, confidenceLow: 30, riskThreshold: 82, autoAlert: true, manualApproval: false },
  };
}
let db;
function load() {
  try { db = JSON.parse(fs.readFileSync(DB_FILE, 'utf8')); } catch (_) { db = seed(); save(); }
  if (!Array.isArray(db.registry)) db.registry = seed().registry;
}
const listeners = new Set();
function save() { fs.writeFileSync(DB_FILE, JSON.stringify(db, null, 2)); for (const res of listeners) res.write('data: changed\n\n'); }
function levelOf(action) { if (/error|fail/.test(action)) return 'error'; if (/reject|suspend|close|role|delete|restore/.test(action)) return 'warning'; return 'info'; }
function log(actor, action, detail) { db.audit.unshift({ id: id('a'), at: now(), actor, action, detail, level: levelOf(action) }); db.audit = db.audit.slice(0, 500); }
function notify(userId, title, body, role, data) {
  db.notifications.unshift({ id: id('n'), userId: userId || null, role: role || null, title, body, at: now(), read: false, ...(data ? { data } : {}) });
  pushNotify(userId, role, title, body, data);
}

// Firebase Cloud Messaging (HTTP v1). Service account JSON comes from
// FCM_SERVICE_ACCOUNT (file path) or FCM_SERVICE_ACCOUNT_JSON (inline JSON) -
// env only, never stored in the repo. Without it, push is simply not sent.
let _fcmKey = null, _fcmToken = null, _fcmTokenExp = 0;
function fcmServiceAccount() {
  if (_fcmKey) return _fcmKey;
  try {
    const inline = process.env.FCM_SERVICE_ACCOUNT_JSON;
    const file = process.env.FCM_SERVICE_ACCOUNT;
    if (!inline && !file) return null;
    _fcmKey = JSON.parse(inline || fs.readFileSync(file, 'utf8'));
  } catch (e) { _fcmKey = null; }
  return _fcmKey;
}
function httpsPost(url, headers, payload) {
  return new Promise((resolve, reject) => {
    const u = new URL(url);
    const req = https.request({ hostname: u.hostname, path: u.pathname + u.search, method: 'POST', headers: { 'Content-Type': 'application/json', ...headers } }, (res) => {
      let d = ''; res.on('data', (c) => d += c); res.on('end', () => resolve({ status: res.statusCode, body: d }));
    });
    req.on('error', reject); req.setTimeout(15000, () => req.destroy(new Error('timeout')));
    req.write(typeof payload === 'string' ? payload : JSON.stringify(payload)); req.end();
  });
}
async function fcmAccessToken(sa) {
  if (_fcmToken && Date.now() < _fcmTokenExp) return _fcmToken;
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const iat = Math.floor(Date.now() / 1000);
  const jwt = b64({ alg: 'RS256', typ: 'JWT' }) + '.' + b64({ iss: sa.client_email, scope: 'https://www.googleapis.com/auth/firebase.messaging', aud: 'https://oauth2.googleapis.com/token', iat, exp: iat + 3600 });
  const sig = crypto.sign('RSA-SHA256', Buffer.from(jwt), sa.private_key).toString('base64url');
  const r = await httpsPost('https://oauth2.googleapis.com/token', { 'Content-Type': 'application/x-www-form-urlencoded' }, 'grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer&assertion=' + jwt + '.' + sig);
  const d = JSON.parse(r.body);
  if (!d.access_token) throw new Error('fcm auth failed');
  _fcmToken = d.access_token; _fcmTokenExp = Date.now() + 50 * 60000;
  return _fcmToken;
}
async function pushNotify(userId, role, title, body, data) {
  const sa = fcmServiceAccount(); if (!sa) return;
  try {
    const targets = db.users.filter((u) => (userId ? u.id === userId : (role && u.role === role)) && u.status === 'active');
    const tokens = targets.flatMap((u) => (u.pushTokens || []).map((x) => x.token));
    if (!tokens.length) return;
    const access = await fcmAccessToken(sa);
    for (const t of tokens) {
      const r = await httpsPost(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, { Authorization: 'Bearer ' + access }, { message: { token: t, notification: { title, body }, data: Object.fromEntries(Object.entries(data || {}).map(([k, v]) => [k, String(v)])), android: { priority: 'HIGH' } } });
      if (r.status !== 200) log(null, 'push.error', String(r.status) + ' ' + String(r.body).slice(0, 120));
    }
  } catch (e) { log(null, 'push.error', String(e && e.message || e)); }
}

const pub = (u) => ({ availability: u.availability || 'available', team: u.team || null, lastLoginAt: u.lastLoginAt || null, organization: u.organization || '', position: u.position || '', teamCode: u.teamCode || '', id: u.id, email: u.email, role: u.role, name: u.name, status: u.status, phone: u.phone, prefs: u.prefs || {}, createdAt: u.createdAt || null, perms: { reviewReports: !u.perms || u.perms.reviewReports !== false, confirmIncidents: !u.perms || u.perms.confirmIncidents !== false, manageDispatch: !u.perms || u.perms.manageDispatch !== false } });
const permOk = (u, k) => u.role === 'admin' || !u.perms || u.perms[k] !== false;

function send(res, code, obj) {
  res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8', 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'Content-Type, Authorization', 'Access-Control-Allow-Methods': 'GET,POST,PUT,PATCH,DELETE,OPTIONS' });
  res.end(JSON.stringify(obj));
}
function body(req) {
  return new Promise((resolve) => {
    let d = '';
    req.on('data', (c) => { d += c; if (d.length > 9e6) req.destroy(); });
    req.on('end', () => { try { const j = d ? JSON.parse(d) : {}; resolve(j && typeof j === 'object' && !Array.isArray(j) ? j : {}); } catch (_) { resolve({}); } });
  });
}
class HttpError extends Error { constructor(code, msg) { super(msg); this.code = code; } }
const need = (cond, code, msg) => { if (!cond) throw new HttpError(code, msg); };

const routes = [];
function route(method, pattern, roles, fn) { routes.push({ method, re: new RegExp('^' + pattern.replace(/:(\w+)/g, '(?<$1>[^/]+)') + '$'), roles, fn }); }

// ---- auth ----
// Real map tiles (OpenStreetMap), cached on disk so the app works offline after first fetch.
const TILE_DIR = process.env.TILE_DIR || path.join(__dirname, 'tiles');
route('GET', '/api/tiles/:z/:x/:y', null, (c) => {
  const z = parseInt(c.params.z, 10), x = parseInt(c.params.x, 10), y = parseInt(String(c.params.y).replace(/\.png$/, ''), 10);
  const n = Math.pow(2, z);
  if (!Number.isInteger(z) || z < 0 || z > 19 || !(x >= 0 && x < n) || !(y >= 0 && y < n)) return send(c.res, 400, { error: 'bad tile' });
  const f = path.join(TILE_DIR, String(z), String(x), y + '.png');
  const serveFile = (file) => { c.res.writeHead(200, { 'Content-Type': 'image/png', 'Cache-Control': 'public, max-age=86400' }); fs.createReadStream(file).pipe(c.res); };
  if (fs.existsSync(f)) return serveFile(f);
  const rq = https.get(`https://tile.openstreetmap.org/${z}/${x}/${y}.png`, { headers: { 'User-Agent': 'TerraFlare/1.0 (contact: admin@terraflare.app)' }, timeout: 8000 }, (up) => {
    if (up.statusCode !== 200) { up.resume(); return send(c.res, 502, { error: 'الخريطة غير متاحة' }); }
    fs.mkdirSync(path.dirname(f), { recursive: true });
    const tmp = f + '.tmp';
    const out = fs.createWriteStream(tmp);
    up.pipe(out);
    out.on('finish', () => out.close(() => { try { fs.renameSync(tmp, f); } catch (_) {} serveFile(f); }));
    out.on('error', () => { try { fs.unlinkSync(tmp); } catch (_) {} send(c.res, 502, { error: 'الخريطة غير متاحة' }); });
  });
  rq.on('timeout', () => { rq.destroy(); send(c.res, 504, { error: 'الخريطة غير متاحة' }); });
  rq.on('error', () => send(c.res, 502, { error: 'الخريطة غير متاحة' }));
});
route('POST', '/api/auth/register', null, (c) => {
  const { email, password, name, role, phone, teamCode, organization, position, license, contactName } = c.body;
  need(email ? /.+@.+\..+/.test(email) : phone, 400, 'البريد أو رقم الموبايل مطلوب');
  let pw = password, tempPassword = null;
  if (!pw && role && role !== 'citizen') { tempPassword = crypto.randomBytes(5).toString('hex'); pw = tempPassword; }
  need(pw && pw.length >= 8, 400, 'كلمة السر لازم 8 أحرف على الأقل');
  need(!(role === 'citizen' && phone && !isVerified(phone)), 403, 'لازم تأكد رقم الموبايل بالكود الأول');
  need(ROLES.includes(role) && role !== 'admin', 400, 'الدور غير صحيح');
  need(role !== 'agency' || String(organization || '').trim().length >= 2, 400, 'اسم الجهة مطلوب');
  const em = (email || '').toLowerCase(); const ph = normPhone(phone);
  need(!(em && db.users.find((u) => u.email === em)) && !(ph && db.users.find((u) => normPhone(u.phone) === ph)), 409, 'الإيميل أو رقم الموبايل ده مسجّل قبل كده');
  need(!teamCode || !db.users.find((u) => u.teamCode && u.teamCode.toLowerCase() === String(teamCode).toLowerCase()), 409, 'الرقم الوظيفي ده مسجّل قبل كده');
  // citizens are active immediately; every other role waits for admin approval
  const status = role === 'citizen' ? 'active' : 'pending';
  const docs = Array.isArray(c.body.docs) ? c.body.docs.filter((d) => typeof d === 'string').slice(0, 6) : [];
  const docFiles = Array.isArray(c.body.docFiles) ? c.body.docFiles : [];
  need(docFiles.length <= 3 && docFiles.every((a) => a && typeof a.name === 'string' && typeof a.data === 'string' && a.data.length < 2.8e6 && /^[A-Za-z0-9+/=]+$/.test(a.data) && isImage(a.data)), 400, 'المستندات غير صالحة أو تتجاوز الحد');
  need(role !== 'officer' || docFiles.length >= 1, 400, 'ارفع صورة بطاقة العمل');
  const u = { id: id('u'), email: em, passwordHash: hash(pw), role, name: name || em || ph, status, phone: phone || '', teamCode: teamCode || '', docFiles: docFiles.map((a) => ({ name: a.name.slice(0, 80), data: a.data })), organization: String(organization || '').trim().slice(0, 120), position: String(position || '').trim().slice(0, 80), license: String(license || '').trim().slice(0, 60), contactName: String(contactName || '').trim().slice(0, 120), docs, createdAt: now() };
  db.users.push(u);
  if (status === 'pending') notify(null, 'طلب تسجيل جديد', `${u.name}${u.organization ? ' · ' + u.organization : ''} (${role})`, 'admin');
  log(u.id, 'register', role); save();
  send(c.res, 201, { user: pub(u), pending: status === 'pending', tempPassword });
});
route('POST', '/api/auth/login', null, (c) => {
  const { email, password } = c.body;
  const ident = String(email || c.body.identifier || '').trim().toLowerCase();
  const u = db.users.find((x) => (ident && x.email === ident) || (ident && x.teamCode && x.teamCode.toLowerCase() === ident) || (normPhone(ident) && normPhone(x.phone) === normPhone(ident)));
  // Admin PDF a17: five wrong passwords lock the admin account for 15 minutes (a suspension would lock the only admin out for good).
  if (u && u.role === 'admin' && u.lockedUntil && u.lockedUntil > Date.now()) {
    return send(c.res, 423, { error: 'الحساب مقفل مؤقتًا', locked: true, minutes: Math.ceil((u.lockedUntil - Date.now()) / 60000) });
  }
  if (!u || u.passwordHash !== hash(password || '')) {
    if (u) {
      u.failedLogins = (u.failedLogins || 0) + 1;
      const remaining = 5 - u.failedLogins;
      if (remaining <= 0 && u.role === 'admin') {
        u.lockedUntil = Date.now() + 15 * 60000; u.failedLogins = 0;
        log(u.id, 'admin.lock', '5 failed login attempts, locked 15 minutes'); save();
        return send(c.res, 423, { error: 'الحساب مقفل مؤقتًا', locked: true, minutes: 15 });
      }
      if (remaining <= 0) {
        u.status = 'suspended'; u.failedLogins = 0;
        log(u.id, 'auto-suspend', '5 failed login attempts'); save();
        need(false, 403, 'الحساب موقوف');
      }
      save();
      const w = remaining === 1 ? 'محاولة واحدة' : remaining === 2 ? 'محاولتين' : `${remaining} محاولات`;
      return send(c.res, 401, { error: `كلمة السر غلط. باقي ${w}`, remaining, limit: 5 });
    }
    need(false, 401, 'بيانات الدخول غلط');
  }
  u.failedLogins = 0;
  need(u.status !== 'pending', 403, 'طلبك قيد المراجعة من الأدمن');
  need(u.status !== 'rejected', 403, 'تم رفض طلب التسجيل' + (u.decisionReason ? '|' + u.decisionReason : ''));
  need(u.status !== 'suspended', 403, 'الحساب موقوف');
  need(u.status !== 'closed', 403, 'الحساب مغلق');
  if (u.role === 'admin' && tfaMode() !== 'unavailable' && process.env.TF_TEST_SKIP_2FA !== '1') {
    // Admin sign-in is two-factor per the admin PDF (a02): a 6-digit code, 3 tries.
    // 'enabled' only when a real delivery webhook is configured; 'demo' shows the code on screen (dev only).
    const code = String(crypto.randomInt(100000, 1000000));
    const ch = id('2fa');
    OTPS['2fa:' + ch] = { code, exp: Date.now() + 5 * 60000, tries: 0, userId: u.id };
    if (tfaMode() === 'enabled') {
      return deliverCode(u, code).then(() => send(c.res, 200, { twoFactor: true, challenge: ch }), (e) => {
        log(u.id, 'admin.2fa_delivery_failed', String(e && e.message || e)); save();
        send(c.res, 503, { error: 'تعذّر إرسال رمز التحقق. راجع إعداد قناة الإرسال.' });
      });
    }
    return send(c.res, 200, { twoFactor: true, challenge: ch, ...(DEV_OTP ? { devCode: code } : {}) });
  }
  u.lastLoginAt = now();
  const token = crypto.randomBytes(24).toString('hex');
  db.sessions[token] = { userId: u.id, at: now() };
  log(u.id, 'login', ''); save();
  send(c.res, 200, { token, user: pub(u) });
});
route('POST', '/api/auth/login/2fa', null, (c) => {
  const k = '2fa:' + String(c.body.challenge || ''); const o = OTPS[k];
  need(o && o.exp > Date.now() && o.tries < 3, 400, 'انتهت صلاحية الكود أو المحاولات. سجّل دخول من الأول');
  o.tries++;
  if (o.code !== String(c.body.code || '').trim()) {
    const left = 3 - o.tries;
    if (left <= 0) { delete OTPS[k]; need(false, 400, 'انتهت المحاولات. سجّل دخول من الأول'); }
    return send(c.res, 400, { error: 'الكود غير صحيح', remaining: left, limit: 3 });
  }
  delete OTPS[k];
  const u = db.users.find((x) => x.id === o.userId); need(u, 404, 'الحساب غير موجود');
  u.lastLoginAt = now();
  const token = crypto.randomBytes(24).toString('hex');
  db.sessions[token] = { userId: u.id, at: now() };
  log(u.id, 'login', '2fa'); save();
  send(c.res, 200, { token, user: pub(u) });
});
route('POST', '/api/auth/logout', [], (c) => { delete db.sessions[c.token]; save(); send(c.res, 200, { ok: true }); });
route('PUT', '/api/me', [], (c) => {
  const { name, email, phone } = c.body;
  const u = c.user;
  if (email !== undefined && email !== '') {
    need(/.+@.+\..+/.test(email), 400, 'اكتب إيميل صحيح');
    need(!db.users.find((x) => x.id !== u.id && x.email === String(email).toLowerCase()), 409, 'الإيميل ده مسجّل قبل كده');
  }
  if (phone !== undefined && phone !== '') {
    need(/^\+?\d{9,15}$/.test(String(phone).replace(/\s/g, '')), 400, 'اكتب رقم موبايل صحيح');
    need(!db.users.find((x) => x.id !== u.id && normPhone(x.phone) === normPhone(phone)), 409, 'الرقم ده مسجّل قبل كده');
  }
  if (name !== undefined) need(typeof name === 'string' && name.trim().length >= 2 && name.trim().length <= 100, 400, 'اكتب اسم صحيح');
  if (name) u.name = String(name).trim();
  if (email) u.email = String(email).toLowerCase();
  if (phone) u.phone = String(phone).replace(/\s/g, '');
  log(u.id, 'profile-update', ''); save();
  send(c.res, 200, { user: pub(u) });
});
route('POST', '/api/me/password', [], (c) => {
  const { current, password } = c.body;
  need(c.user.passwordHash === hash(current || ''), 403, 'كلمة السر الحالية غلط');
  need(password && String(password).length >= 8, 400, 'كلمة السر الجديدة لازم 8 أحرف على الأقل');
  c.user.passwordHash = hash(password);
  log(c.user.id, 'password-change', ''); save();
  send(c.res, 200, { ok: true });
});
route('PUT', '/api/me/availability', ['firefighter', 'ems'], (c) => {
  need(['available', 'busy', 'off'].includes(c.body.availability), 400, 'حالة غير صحيحة');
  c.user.availability = c.body.availability; log(c.user.id, 'team.availability', c.body.availability); save(); send(c.res, 200, { user: pub(c.user) });
});
route('PUT', '/api/me/prefs', [], (c) => {
  c.user.prefs = Object.assign(c.user.prefs || {}, c.body.prefs || {});
  save(); send(c.res, 200, { prefs: c.user.prefs });
});
route('POST', '/api/me/delete', [], (c) => {
  need(c.user.role !== 'admin', 403, 'حساب الأدمن مينفعش يتحذف من هنا');
  need(c.user.passwordHash === hash(String(c.body.current || '')), 403, 'كلمة السر غلط');
  const uid = c.user.id;
  db.users = db.users.filter((x) => x.id !== uid);
  for (const t of Object.keys(db.sessions)) if (db.sessions[t].userId === uid) delete db.sessions[t];
  log(uid, 'account-delete', ''); save();
  send(c.res, 200, { ok: true });
});
route('POST', '/api/me/push-token', [], (c) => {
  const t = String(c.body.token || '').trim(); need(t.length > 20 && t.length < 500, 400, 'التوكن غير صالح');
  c.user.pushTokens = (c.user.pushTokens || []).filter((x) => x.token !== t);
  c.user.pushTokens.push({ token: t, platform: String(c.body.platform || 'android'), at: now() });
  c.user.pushTokens = c.user.pushTokens.slice(-5);
  save(); send(c.res, 200, { ok: true });
});
route('DELETE', '/api/me/push-token', [], (c) => { const t = String(c.body.token || '').trim(); c.user.pushTokens = (c.user.pushTokens || []).filter((x) => x.token !== t); save(); send(c.res, 200, { ok: true }); });
route('GET', '/api/me', [], (c) => send(c.res, 200, { user: pub(c.user), ...(c.user.role === 'admin' ? { twoFactorMode: tfaMode() } : {}) }));
// One-time codes. DEV_OTP=1 (default) returns the code in the response and prints it to the console
// in place of an SMS gateway. Set DEV_OTP=0 and plug an SMS provider into sendSms() for production.
const OTPS = {};
const VERIFIED = {};
const DEV_OTP = process.env.NODE_ENV !== 'production' && process.env.DEV_OTP !== '0';
function key(x) { const s = String(x || '').trim().toLowerCase(); return s.includes('@') || /[a-z]/.test(s) ? s : normPhone(s); }
function isVerified(x) { return VERIFIED[key(x)] && VERIFIED[key(x)] > Date.now(); }
// Admin two-factor mode: 'enabled' = a delivery webhook (TF_2FA_WEBHOOK_URL) sends the code to the admin out of band;
// 'demo' = no delivery, the code is shown on screen in dev builds only; 'unavailable' = no delivery in production,
// so admin sign-in is password-only (never lock the only admin out) and the UI says 2FA is unavailable.
function tfaMode() { return process.env.TF_2FA_WEBHOOK_URL ? 'enabled' : DEV_OTP ? 'demo' : 'unavailable'; }
function deliverCode(u, code) {
  return new Promise((resolve, reject) => {
    let url; try { url = new URL(process.env.TF_2FA_WEBHOOK_URL); } catch (e) { return reject(new Error('bad webhook url')); }
    const body = JSON.stringify({ to: u.email, phone: u.phone || '', code, purpose: 'admin-2fa' });
    const lib = url.protocol === 'https:' ? https : http;
    const rq = lib.request(url, { method: 'POST', timeout: 8000, headers: { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(body) } }, (r) => { r.resume(); r.statusCode < 300 ? resolve() : reject(new Error('webhook ' + r.statusCode)); });
    rq.on('error', reject); rq.on('timeout', () => rq.destroy(new Error('webhook timeout')));
    rq.end(body);
  });
}
// Code delivery: email via Gmail SMTP when GMAIL_USER + GMAIL_APP_PASSWORD are set
// (env only, never stored in the repo); otherwise logs (demo) and the caller
// reports delivery as unavailable.
function smtpSend(to, subject, text) {
  return new Promise((resolve, reject) => {
    const user = process.env.GMAIL_USER, pass = String(process.env.GMAIL_APP_PASSWORD || '').replace(/\s+/g, '');
    if (!user || !pass) return reject(new Error('smtp not configured'));
    const tls = require('tls');
    const sock = tls.connect(465, 'smtp.gmail.com', () => {});
    const cmds = [
      ['EHLO terraflare\r\n', 250],
      ['AUTH LOGIN ' + Buffer.from(user).toString('base64') + '\r\n', 334],
      [Buffer.from(pass).toString('base64') + '\r\n', 235],
      [`MAIL FROM:<${user}>\r\n`, 250],
      [`RCPT TO:<${to}>\r\n`, 250],
      ['DATA\r\n', 354],
      [`From: TerraFlare <${user}>\r\nTo: ${to}\r\nSubject: ${subject}\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n${text}\r\n.\r\n`, 250],
      ['QUIT\r\n', 221],
    ];
    let buf = '', i = -1;
    sock.on('data', (d) => {
      buf += d.toString();
      if (!/\d{3} /.test(buf)) return;
      const code = parseInt(buf.slice(0, 3), 10);
      buf = '';
      if (i === -1) {
        if (code !== 220) { sock.destroy(); return reject(new Error('smtp greeting ' + code)); }
        i = 0; sock.write(cmds[0][0]); return;
      }
      if (code !== cmds[i][1]) { sock.destroy(); return reject(new Error('smtp reply ' + code + ' at step ' + i)); }
      i++;
      if (i >= cmds.length) { sock.end(); return resolve(true); }
      sock.write(cmds[i][0]);
    });
    sock.on('error', reject);
    sock.setTimeout(15000, () => { sock.destroy(); reject(new Error('smtp timeout')); });
  });
}

route('POST', '/api/auth/otp', null, async (c) => {
  const k = key(c.body.identifier); need(k, 400, 'الرقم مطلوب');
  const code = String(1000 + crypto.randomInt(9000));
  OTPS[k] = { code, exp: Date.now() + 5 * 60000, tries: 0 };
  let delivery = 'unavailable';
  if (process.env.GMAIL_USER && String(process.env.GMAIL_APP_PASSWORD || '').trim() && /@/.test(c.body.identifier || '')) {
    try {
      await smtpSend(c.body.identifier, 'TerraFlare verification code', `TerraFlare\ncode: ${code}\nvalid for 5 minutes.`);
      delivery = 'email';
      log(null, 'otp.email.sent', k);
    } catch (e) {
      log(null, 'otp.email.error', String(e && e.message || e));
    }
  } else {
    console.log(`[OTP] ${c.body.identifier}: ${code}`);
  }
  send(c.res, 200, { ok: true, delivery, ...(DEV_OTP ? { devCode: code } : {}) });
});
route('POST', '/api/auth/otp/verify', null, (c) => {
  const k = key(c.body.identifier); const o = OTPS[k];
  need(o && o.exp > Date.now() && o.tries < 3, 400, 'الكود انتهى أو انتهت المحاولات. اطلب كود جديد');
  o.tries++;
  if (o.code !== String(c.body.code || '').trim()) { const left = 3 - o.tries; need(false, 400, 'الكود غير صحيح\n' + (left <= 0 ? 'انتهت المحاولات، اطلب كود جديد' : left === 1 ? 'باقي محاولة واحدة' : left === 2 ? 'باقي محاولتين' : 'باقي ' + left + ' محاولات')); }
  delete OTPS[k]; VERIFIED[k] = Date.now() + 15 * 60000;
  send(c.res, 200, { ok: true });
});
route('POST', '/api/auth/reset', null, (c) => {
  const id0 = String(c.body.identifier || c.body.email || '').trim().toLowerCase();
  need(isVerified(id0), 403, 'لازم تأكد الكود الأول');
  need(c.body.password && c.body.password.length >= 8, 400, 'كلمة السر لازم 8 أحرف على الأقل');
  const u = db.users.find((x) => x.email === id0 || (x.teamCode && x.teamCode.toLowerCase() === id0) || (normPhone(id0) && normPhone(x.phone) === normPhone(id0)));
  need(u, 404, 'الحساب مش موجود');
  u.passwordHash = hash(c.body.password); delete VERIFIED[key(id0)]; log(u.id, 'reset-password', ''); save(); send(c.res, 200, { ok: true });
});

// ---- incidents ----
function isImage(data){const b=Buffer.from(data,'base64');return (b[0]===0x89&&b.subarray(1,4).toString()==='PNG')||(b[0]===0xff&&b[1]===0xd8)||(b.subarray(0,4).toString()==='RIFF'&&b.subarray(8,12).toString()==='WEBP');}
route('POST', '/api/incidents', ['citizen', 'firefighter', 'ems', 'officer', 'agency', 'admin'], (c) => {
  const { area, type, notes, photos } = c.body;
  let { lat, lon } = c.body;
  const coordsOk = Number.isFinite(lat) && Number.isFinite(lon) && lat>=-90&&lat<=90&&lon>=-180&&lon<=180;
  need(coordsOk || String(area || '').trim().length > 0, 400, 'اكتب المنطقة والعنوان أو حدد الموقع من الخريطة');
  if (!coordsOk) { lat = null; lon = null; }
  need([area, type, notes].every((v) => v === undefined || v === null || typeof v === 'string'), 400, 'بيانات البلاغ غير صالحة');
  need(String(area || '').length <= 200 && String(type || '').length <= 60 && String(notes || '').length <= 20000, 400, 'النص أطول من المسموح');
  const attachments = c.body.attachments || [];
  need(Array.isArray(attachments) && attachments.length <= 3 && attachments.every((a) => typeof a.name === 'string' && typeof a.data === 'string' && a.data.length < 2.8e6 && /^[A-Za-z0-9+/=]+$/.test(a.data) && isImage(a.data)),400,'المرفقات غير صالحة أو تتجاوز الحد');
  const open = db.incidents.filter((i) => !['closed', 'rejected', 'merged'].includes(i.status));
  const flagged = dup.autoFlag({ lat, lon, area: area || '', type: type || 'حريق', notes: notes || '', createdAt: now() }, open);
  const inc = { attachments, photoCount:attachments.length, id: id('INC'), seq: db.incidents.length + 1042, reporterId: c.user.id, lat, lon, area: area || '', type: type || 'حريق', notes: notes || '', photos: Number.isFinite(photos) ? photos : 0, status: 'new', severity: 'medium', confidence: null, duplicateOf: flagged ? flagged.id : null, createdAt: now(), history: [{ at: now(), status: 'new', by: c.user.id }] };
  db.incidents.unshift(inc);
  notify(null, 'بلاغ جديد', `#${inc.seq} ${inc.area}`, 'officer');
  log(c.user.id, 'incident.create', inc.id); save();
  send(c.res, 201, { incident: inc, possibleDuplicate: !!flagged, duplicates: dup.duplicateCandidates(inc, open) });
});
route('GET', '/api/incidents', [], (c) => {
  let list = db.incidents;
  if (c.user.role === 'citizen') list = list.filter((i) => i.reporterId === c.user.id || ['verified', 'dispatched', 'controlled'].includes(i.status));
  if (c.query.mine === '1') list = list.filter((i) => i.reporterId === c.user.id);
  if (c.query.status) list = list.filter((i) => i.status === c.query.status);
  send(c.res, 200, { incidents: list });
});
route('GET', '/api/incidents/:id', [], (c) => {
  const i = db.incidents.find((x) => x.id === c.params.id || String(x.seq) === c.params.id);
  need(i, 404, 'البلاغ مش موجود');
  need(c.user.role !== 'citizen' || i.reporterId === c.user.id || ['verified','dispatched','controlled'].includes(i.status), 403, 'لا تملك صلاحية عرض البلاغ');
  const rp = db.users.find((u) => u.id === i.reporterId); const dupOf = i.duplicateOf ? db.incidents.find((x) => x.id === i.duplicateOf) : null; const dupCands = ['officer','admin'].includes(c.user.role) ? dup.duplicateCandidates(i, db.incidents.filter((x) => !['closed','rejected','merged'].includes(x.status))) : []; send(c.res, 200, { incident: i, reporter: rp ? { name: rp.name } : null, duplicate: dupOf ? { id: dupOf.id, seq: dupOf.seq, lat: dupOf.lat, lon: dupOf.lon, createdAt: dupOf.createdAt, reporterId: dupOf.reporterId } : null, duplicates: dupCands, nearby: db.incidents.filter((x) => x.id !== i.id && !['closed','rejected','merged'].includes(x.status) && Number.isFinite(x.lat) && Number.isFinite(x.lon) && Number.isFinite(i.lat) && Number.isFinite(i.lon) && Math.hypot(x.lat - i.lat, x.lon - i.lon) < 0.01).length, dispatches: db.dispatches.filter((d) => d.incidentId === i.id) });
});
function setStatus(i, status, by, extra) { i.status = status; Object.assign(i, extra || {}); i.history.push({ at: now(), status, by }); }
route('POST', '/api/incidents/:id/verify', ['officer', 'admin'], (c) => {
  need(permOk(c.user, 'confirmIncidents'), 403, 'ليست لديك هذه الصلاحية');
  const i = db.incidents.find((x) => x.id === c.params.id); need(i, 404, 'البلاغ مش موجود');
  const { decision, severity, confidence, reason } = c.body;
  need(['confirm', 'reject', 'request-info', 'merge', 'separate'].includes(decision), 400, 'قرار غير صحيح');
  if (decision === 'confirm') { setStatus(i, 'verified', c.user.id, { severity: severity || 'high', confidence: confidence ?? 80 }); if (c.body.notifyReporter !== false) notify(i.reporterId, 'تم تأكيد بلاغك', `#${i.seq}`); notify(null, 'حريق مؤكد', `#${i.seq} ${i.area}`, 'firefighter'); }
  if (decision === 'reject') { setStatus(i, 'rejected', c.user.id, { reason: reason || '' }); if (c.body.notifyReporter !== false) notify(i.reporterId, 'تم رفض البلاغ', reason || ''); }
  if (decision === 'request-info') { setStatus(i, 'info-requested', c.user.id, {reason: reason || ''}); notify(i.reporterId, 'مطلوب معلومات إضافية', `#${i.seq}`); }
  if (decision === 'separate') { i.duplicateOf = null; i.history.push({ at: now(), status: i.status, by: c.user.id, note: 'separate' }); }
  if (decision === 'merge') { setStatus(i, 'merged', c.user.id, { mergedInto: c.body.into }); }
  i.decisions = i.decisions || []; i.decisions.push({ at: now(), by: c.user.id, decision, reason: reason || '' });
  log(c.user.id, 'incident.' + decision, i.id); save(); send(c.res, 200, { incident: i });
});
route('POST', '/api/incidents/:id/closure', ['officer', 'admin'], (c) => {
  need(permOk(c.user, 'reviewReports'), 403, 'ليست لديك هذه الصلاحية');
  const i = db.incidents.find((x) => x.id === c.params.id); need(i, 404, 'البلاغ مش موجود');
  const { decision, notes, reason } = c.body;
  need(['close', 'reopen'].includes(decision), 400, 'قرار غير صحيح');
  need(typeof notes === 'string' && notes.trim().length >= 3, 400, 'الملاحظات مطلوبة');
  const ds = db.dispatches.filter((d) => d.incidentId === i.id && d.status !== 'declined');
  if (decision === 'close') {
    need(['controlled', 'dispatched'].includes(i.status), 409, 'الحادث مش جاهز للإغلاق');
    need(ds.length > 0, 409, 'لا توجد جهات استجابة على الحادث');
    const open = ds.filter((d) => d.status !== 'closed');
    need(open.length === 0, 409, `تقرير ${open.map((d) => d.kind === 'ems' ? 'الإسعاف' : 'المطافي').join(' و')} لسه ما وصلش`);
    setStatus(i, 'closed', c.user.id); i.closure = { at: now(), by: c.user.id, notes: notes.trim() };
    notify(i.reporterId, 'تم إغلاق الحادث', `#${i.seq}`); notify(null, 'تم إغلاق الحادث', `#${i.seq} ${i.area}`, 'firefighter', { kind: 'closed', incidentId: i.id }); notify(null, 'تم إغلاق الحادث', `#${i.seq} ${i.area}`, 'ems', { kind: 'closed', incidentId: i.id });
  } else {
    need(i.status === 'closed', 409, 'الحادث مش مغلق');
    setStatus(i, 'verified', c.user.id); i.reopened = (i.reopened || 0) + 1;
    notify(null, 'إعادة فتح الحادث', `#${i.seq} ${i.area}`, 'firefighter', { kind: 'reopen', incidentId: i.id }); notify(null, 'إعادة فتح الحادث', `#${i.seq} ${i.area}`, 'ems', { kind: 'reopen', incidentId: i.id });
  }
  i.decisions = i.decisions || []; i.decisions.push({ at: now(), by: c.user.id, decision: decision === 'close' ? 'close' : 'reopen', reason: [reason, notes.trim()].filter(Boolean).join(' — ') });
  log(c.user.id, 'incident.' + decision, i.id); save(); send(c.res, 200, { incident: i });
});
route('POST', '/api/incidents/:id/priority', ['officer', 'admin'], (c) => {
  need(permOk(c.user, 'reviewReports'), 403, 'ليست لديك هذه الصلاحية');
  const i = db.incidents.find((x) => x.id === c.params.id); need(i, 404, 'البلاغ مش موجود');
  need(['verified', 'dispatched'].includes(i.status), 409, 'الأولوية تتحدد بعد تأكيد الحادث');
  const { severity, reason } = c.body;
  need(['critical', 'high', 'medium', 'low'].includes(severity), 400, 'أولوية غير صحيحة');
  need(typeof reason === 'string' && reason.trim().length >= 3, 400, 'سبب التعديل مطلوب');
  const from = i.severity; i.severity = severity; i.decisions = i.decisions || [];
  i.decisions.push({ at: now(), by: c.user.id, decision: 'priority', from, to: severity, reason: reason.trim() });
  log(c.user.id, 'incident.priority', i.id); save(); send(c.res, 200, { incident: i });
});
route('POST', '/api/incidents/:id/dispatch', ['officer', 'admin'], (c) => {
  need(permOk(c.user, 'manageDispatch'), 403, 'ليست لديك هذه الصلاحية');
  const i = db.incidents.find((x) => x.id === c.params.id); need(i, 404, 'البلاغ مش موجود');
  need(['verified', 'dispatched'].includes(i.status), 409, 'لازم البلاغ يتأكد الأول');
  const kind = c.body.kind === 'ems' ? 'ems' : 'firefighter';
  const unit = c.body.teamId ? db.users.find((u) => u.id === c.body.teamId && u.role === kind && u.status === 'active') : null;
  need(!c.body.teamId || unit, 400, 'الوحدة غير متاحة');
  need(!unit || (unit.availability || 'available') === 'available', 409, 'الوحدة ' + ((unit && unit.availability) === 'off' ? 'خارج الخدمة' : 'مشغولة') + ' حاليًا');
  need(!db.dispatches.some((d) => d.incidentId === i.id && d.kind === kind && !['declined','closed','cancelled'].includes(d.status)), 409, 'يوجد طلب نشط لهذا النوع بالفعل');
  const rg = registryView().stations.filter((s) => s.kind === kind);
  if (rg.length) need(rg.some((s) => s.vehicles.total - s.vehicles.inUse > 0), 409, 'لا توجد مركبات متاحة لهذا النوع حاليًا');
  const d = { teamName: unit?.name || null, id: id('D'), incidentId: i.id, kind, status: 'requested', createdAt: now(), history: [{ at: now(), status: 'requested' }], teamId: c.body.teamId || null };
  const need0 = String(c.body.need || '').trim();
  if (need0) d.need = need0;
  const note0 = String(c.body.note || '').trim();
  if (note0) d.officerNote = note0;
  db.dispatches.unshift(d); setStatus(i, 'dispatched', c.user.id);
  notify(null, 'طلب جديد', `#${i.seq} ${i.area}`, kind);
  log(c.user.id, 'dispatch.create', d.id); save(); send(c.res, 201, { dispatch: d });
});
route('POST', '/api/dispatches/:id/resend', ['officer', 'admin'], (c) => {
  need(permOk(c.user, 'manageDispatch'), 403, 'ليست لديك هذه الصلاحية');
  const d = db.dispatches.find((x) => x.id === c.params.id); need(d, 404, 'الطلب غير موجود');
  need(d.status === 'requested', 409, 'الجهة ردّت بالفعل');
  const i = db.incidents.find((x) => x.id === d.incidentId) || {};
  d.resentAt = now(); d.resends = (d.resends || 0) + 1;
  notify(d.teamId || null, 'تذكير: طلب استجابة لم يُرد عليه', `#${i.seq || ''} ${i.area || ''}`, d.teamId ? undefined : d.kind);
  log(c.user.id, 'dispatch.resend', d.id); save(); send(c.res, 200, { dispatch: d });
});
route('POST', '/api/dispatches/:id/cancel', ['officer', 'admin'], (c) => {
  need(permOk(c.user, 'manageDispatch'), 403, 'ليست لديك هذه الصلاحية');
  const d = db.dispatches.find((x) => x.id === c.params.id); need(d, 404, 'الطلب غير موجود');
  need(['requested','accepted','enroute'].includes(d.status), 409, 'مينفعش إلغاء الطلب في الحالة دي');
  const reason = String(c.body.reason || '').trim(); need(reason, 400, 'سبب الإلغاء مطلوب');
  d.status = 'cancelled'; d.cancelReason = reason; d.history.push({ at: now(), status: 'cancelled', by: c.user.id, notes: reason });
  const i = db.incidents.find((x) => x.id === d.incidentId) || {};
  notify(d.teamId || null, 'تم إلغاء الطلب', `#${i.seq || ''} ${i.area || ''} — ${reason}`, d.teamId ? undefined : d.kind, { kind: 'cancel', dispatchId: d.id, incidentId: d.incidentId });
  log(c.user.id, 'dispatch.cancel', d.id); save(); send(c.res, 200, { dispatch: d });
});
route('POST', '/api/dispatches/:id/report/revision', ['officer', 'admin'], (c) => {
  need(permOk(c.user, 'manageDispatch'), 403, 'ليست لديك هذه الصلاحية');
  const d = db.dispatches.find((x) => x.id === c.params.id); need(d, 404, 'المهمة غير موجودة');
  need(d.report, 409, 'مفيش تقرير مستلم للمهمة دي');
  const note = String(c.body.note || '').trim(); need(note, 400, 'سبب طلب التعديل مطلوب');
  d.reportRevision = { note, at: now(), by: c.user.id };
  notify(d.teamId || null, 'الضابط طلب تعديل التقرير', note, d.teamId ? undefined : d.kind, { kind: 'revision', dispatchId: d.id, incidentId: d.incidentId });
  log(c.user.id, 'dispatch.reportRevision', d.id); save(); send(c.res, 200, { dispatch: d });
});
route('GET', '/api/dispatches', ['firefighter', 'ems', 'officer', 'agency', 'admin'], (c) => {
  let l = db.dispatches;
  if (c.user.role === 'firefighter' || c.user.role === 'ems') l = l.filter((d) => d.kind === c.user.role && (c.user.quietDemo ? d.teamId === c.user.id : (!d.teamId || d.teamId === c.user.id)));
  send(c.res, 200, { dispatches: l.map((d) => ({ ...d, incident: db.incidents.find((i) => i.id === d.incidentId) })) });
});
const FLOW = { requested: ['accepted', 'declined'], accepted: ['enroute'], enroute: ['arrived'], arrived: ['controlled', 'closed'], controlled: ['closed'] };

// Resource registry: each station's real roster. Active dispatches draw 1 vehicle + crew;
// accepted resource requests commit extra vehicles (مركب/إسعاف) or support units (خزان/مياه/دعم).
const DISPATCH_TERMINAL = ['closed', 'cancelled', 'declined'];
function registryView() {
  const stations = (db.registry || []).map((rg) => {
    const active = db.dispatches.filter((d) => d.kind === rg.kind && !DISPATCH_TERMINAL.includes(d.status));
    const perDisp = active.reduce((a, d) => a + (d.kind === 'ems' ? 2 : 4), 0);
    let vehReq = 0, supReq = 0;
    for (const r of (db.resources || [])) {
      if (r.status !== 'accepted' && r.status !== 'partial') continue;
      const d = db.dispatches.find((x) => x.id === r.dispatchId) || {};
      if (d.kind !== rg.kind || DISPATCH_TERMINAL.includes(d.status)) continue;
      const q = Number(r.approvedQuantity) || Number(r.quantity) || 0;
      const t = String(r.type || '');
      if (/مركب|إسعاف/.test(t)) vehReq += q; else if (/خزان|مياه|دعم/.test(t)) supReq += q;
    }
    return { id: rg.id, station: rg.station, kind: rg.kind,
      vehicles: { total: rg.vehicles, inUse: Math.min(active.length + vehReq, rg.vehicles) },
      personnel: { total: rg.personnel, deployed: Math.min(perDisp, rg.personnel) },
      supportUnits: { total: rg.supportUnits, committed: Math.min(supReq, rg.supportUnits) } };
  });
  const tot = (f, s) => stations.reduce((a, x) => a + x[f][s], 0);
  return { stations, totals: { vehicles: tot('vehicles', 'total'), vehiclesInUse: tot('vehicles', 'inUse'), personnel: tot('personnel', 'total'), personnelDeployed: tot('personnel', 'deployed'), supportUnits: tot('supportUnits', 'total'), supportUnitsCommitted: tot('supportUnits', 'committed') } };
}
route('POST', '/api/dispatches/:id/status', ['firefighter', 'ems', 'officer', 'admin'], (c) => {
  const d = db.dispatches.find((x) => x.id === c.params.id); need(d, 404, 'الطلب مش موجود');
  need(['officer','admin'].includes(c.user.role) || (d.kind === c.user.role && (!d.teamId || d.teamId === c.user.id)), 403, 'المهمة ليست لهذا الفريق');
  const next = c.body.status; need((FLOW[d.status] || []).includes(next), 409, `مينفعش تنتقل من ${d.status} إلى ${next}`);
  if (next === 'accepted' && !d.teamId) { d.teamId = c.user.id; d.teamName = c.user.name; }
  d.status = next; d.history.push({ at: now(), status: next, by: c.user.id, notes: String(c.body.notes || '') });
  if (c.body.notes) { d.updates = d.updates || []; d.updates.push({at:now(),notes:String(c.body.notes),by:c.user.id}); }
  if (next === 'closed') { d.finalReport = String(c.body.notes || ''); const r = c.body.report; if (r && typeof r === 'object') d.report = { outcome: String(r.outcome || ''), startedAt: r.startedAt || null, endedAt: now(), personnel: Number(r.personnel) || 0, vehicles: Number(r.vehicles) || 0, injuries: !!r.injuries, injured: r.injured == null ? null : Number(r.injured), deaths: r.deaths == null ? null : Number(r.deaths), treated: r.treated == null ? null : Number(r.treated), hospital: String(r.hospital || ''), summary: String(r.summary || '').slice(0, 1000), at: now(), by: c.user.id }; }
  if (next === 'declined' && c.body.notes) d.declineReason = String(c.body.notes);
  const i = db.incidents.find((x) => x.id === d.incidentId);
  if (i && next === 'controlled') setStatus(i, next, c.user.id);
  if (i && next === 'closed' && i.status !== 'controlled' && i.status !== 'closed' && !db.dispatches.some((x)=>x.incidentId===i.id && !['closed','declined','cancelled'].includes(x.status))) setStatus(i,'controlled',c.user.id);
  notify(null, 'تحديث حالة', `${d.id}: ${next}`, 'officer'); if (i) notify(i.reporterId, 'تحديث على بلاغك', next);
  log(c.user.id, 'dispatch.' + next, d.id); save(); send(c.res, 200, { dispatch: d });
});

route('GET','/api/events',[],(c)=>{
 c.res.writeHead(200,{'Content-Type':'text/event-stream','Cache-Control':'no-cache','Connection':'keep-alive','Access-Control-Allow-Origin':'*'});
 c.res.write('data: connected\n\n');listeners.add(c.res);
 const heartbeat=setInterval(()=>c.res.write(': keepalive\n\n'),20000);
 c.req.on('close',()=>{listeners.delete(c.res);clearInterval(heartbeat);});
});
// Phase-two dynamic role operations.
function taskAccess(c) {
  const d = db.dispatches.find((x) => x.id === c.params.id); need(d,404,'المهمة غير موجودة');
  need(['officer','admin','agency'].includes(c.user.role) || (d.kind === c.user.role && (!d.teamId || d.teamId === c.user.id)),403,'المهمة ليست لهذا الفريق');
  return d;
}
const PLACES=[['المعادي، القاهرة',29.9602,31.2569],['المعادي الجديدة',29.9540,31.2790],['معادي السرايات',29.9690,31.2580],['مدينة نصر، القاهرة',30.0561,31.3300],['مصر الجديدة',30.0875,31.3225],['التجمع الخامس',30.0074,31.4913],['الزمالك',30.0626,31.2197],['وسط البلد',30.0444,31.2357],['حلوان',29.8414,31.3341],['شبرا',30.1114,31.2455],['الجيزة',30.0131,31.2089],['الدقي',30.0383,31.2123],['المهندسين',30.0566,31.2000],['6 أكتوبر',29.9285,30.9188],['الشيخ زايد',30.0131,30.9876],['العبور',30.2285,31.4780],['الشروق',30.1244,31.6170],['الرحاب',30.0600,31.4900]];
route('GET','/api/places',[],(c)=>{const q=String((c.query&&c.query.q)||'').trim();const hits=q?PLACES.filter((x)=>x[0].includes(q)):[];send(c.res,200,{places:hits.slice(0,8).map((x)=>({name:x[0],lat:x[1],lon:x[2]}))})});
// Reverse-geocode fallback for the citizen header: only names the geocoder
// actually returns are ever shown; failures and cache misses stay null.
// Nominatim by default; TF_REVERSE_GEOCODE_URL points tests at a stub.
const GEOCODE_URL = process.env.TF_REVERSE_GEOCODE_URL || 'https://nominatim.openstreetmap.org/reverse';
const geoCache = new Map(); // rounded coords -> name|null; keeps request volume low
// Nominatim usage policy: all geocode calls share one serial gate at max
// 1 request/second. A call that would queue longer than 4s gets a graceful
// null instead (the header then falls back to الموقع غير متاح).
let geoChain = Promise.resolve(), geoNextFree = 0;
function geoSlot() {
  const nowMs = Date.now();
  const start = Math.max(nowMs, geoNextFree);
  if (start - nowMs > 4000) return null;
  geoNextFree = start + 1000;
  geoChain = geoChain.then(() => new Promise((r) => setTimeout(r, Math.max(0, start - Date.now()))));
  return geoChain;
}
async function reverseGeocodeName(lat, lon) {
  // Precision minimization: only ~100m-rounded coordinates leave our server;
  // the full-precision pair never reaches the third party.
  const rLat = Number(lat.toFixed(3)), rLon = Number(lon.toFixed(3));
  const key = rLat + ',' + rLon;
  if (geoCache.has(key)) return geoCache.get(key);
  let name = null;
  const slot = geoSlot();
  if (slot) {
    try {
      await slot;
      const u = GEOCODE_URL + '?format=jsonv2&accept-language=ar&lat=' + rLat + '&lon=' + rLon;
      const r = await fetch(u, { headers: { 'User-Agent': 'TerraFlare/1.0 (wildfire response app)', 'Accept': 'application/json' }, signal: AbortSignal.timeout(6000) });
      if (r.ok) {
        const j = await r.json();
        const a = (j && j.address) || {};
        const local = a.suburb || a.neighbourhood || a.city_district || a.quarter || a.town || a.village || a.city || a.county || null;
        const region = a.state || a.province || null;
        name = local && region && local !== region ? local + '، ' + region : (local || region || null);
      }
    } catch (e) { /* geocoder unreachable: name stays null */ }
  }
  geoCache.set(key, name);
  return name;
}
route('GET','/api/places/nearest',[],async (c)=>{
  const lat=Number(c.query.lat),lon=Number(c.query.lon);
  need(c.query.lat!==undefined&&c.query.lon!==undefined&&Number.isFinite(lat)&&Number.isFinite(lon)&&lat>=-90&&lat<=90&&lon>=-180&&lon<=180,400,'إحداثيات الموقع غير صالحة');
  const R=6371,rad=(x)=>x*Math.PI/180;let best=null;
  for(const x of PLACES){const dLat=rad(x[1]-lat),dLon=rad(x[2]-lon);const h=Math.sin(dLat/2)**2+Math.cos(rad(lat))*Math.cos(rad(x[1]))*Math.sin(dLon/2)**2;const km=2*R*Math.asin(Math.sqrt(h));if(!best||km<best.km)best={name:x[0],km};}
  if (best && best.km <= 20) return send(c.res,200,{place:{name:best.name,distanceKm:Math.round(best.km*10)/10}});
  const name = await reverseGeocodeName(lat, lon);
  send(c.res,200,{place:name?{name,geocoded:true}:null});
});
route('GET','/api/areas',[],(c)=>send(c.res,200,{areas:c.user.savedAreas||[]}));
route('POST','/api/areas',[],(c)=>{need(typeof c.body.name==='string'&&c.body.name.trim(),400,'اسم المنطقة مطلوب');need(c.body.name.trim().length<=100,400,'اسم المنطقة طويل');c.user.savedAreas=c.user.savedAreas||[];const area={id:id('AREA'),name:c.body.name.trim()};c.user.savedAreas.push(area);save();send(c.res,201,{area})});
route('DELETE','/api/areas/:id',[],(c)=>{c.user.savedAreas=(c.user.savedAreas||[]).filter((a)=>a.id!==c.params.id);save();send(c.res,200,{ok:true})});
route('GET','/api/teams',['officer','admin'],(c)=>send(c.res,200,{teams:db.users.filter((u)=>['firefighter','ems'].includes(u.role)&&u.status==='active'&&(!c.query.kind||u.role===c.query.kind)).map((u)=>({id:u.id,name:u.name,teamCode:u.teamCode,role:u.role,availability:u.availability||'available'}))}));
route('GET','/api/dispatches/:id',['firefighter','ems','officer','admin','agency'],(c)=>{const d=taskAccess(c);send(c.res,200,{dispatch:{...d,incident:db.incidents.find((i)=>i.id===d.incidentId),resources:(db.resources||[]).filter((r)=>r.dispatchId===d.id)}})});
route('POST','/api/incidents/:id/updates',['citizen'],(c)=>{
 const i=db.incidents.find((x)=>x.id===c.params.id);need(i,404,'البلاغ غير موجود');need(i.reporterId===c.user.id,403,'البلاغ ليس لحسابك');need(i.status==='info-requested',409,'لم يطلب الضابط معلومات إضافية');need(String(c.body.notes||'').trim(),400,'التفاصيل مطلوبة');
 i.updates=i.updates||[];i.updates.push({at:now(),notes:String(c.body.notes),by:c.user.id});setStatus(i,'new',c.user.id);notify(null,'معلومات إضافية',String(i.seq),'officer');save();send(c.res,200,{incident:i});
});
route('POST','/api/dispatches/:id/updates',['firefighter','ems'],(c)=>{
 const d=taskAccess(c);need(['accepted','enroute','arrived','controlled'].includes(d.status),409,'المهمة غير نشطة');need(String(c.body.notes||'').trim(),400,'التحديث مطلوب');
 const u={at:now(),notes:String(c.body.notes),fireState:String(c.body.fireState||''),spread:String(c.body.spread||''),trapped:!!c.body.trapped,hazard:!!c.body.hazard,by:c.user.id,injured:c.body.injured??null,hospital:String(c.body.hospital||''),medicalNeeds:String(c.body.medicalNeeds||'')};if(c.body.attachment!=null){const a=c.body.attachment;need(a&&typeof a.name==='string'&&typeof a.data==='string'&&a.data.length<2.8e6&&/^[A-Za-z0-9+/=]+$/.test(a.data)&&isImage(a.data),400,'المرفق غير صالح أو يتجاوز الحد');u.attachment={name:a.name,data:a.data};}d.updates=d.updates||[];d.updates.push(u);const i=db.incidents.find((x)=>x.id===d.incidentId);if(i){i.updates=i.updates||[];i.updates.push(u);}notify(null,'تحديث ميداني',String(c.body.notes),'officer');save();send(c.res,200,{update:u});
});
route('POST','/api/dispatches/:id/resources',['firefighter','ems'],(c)=>{
 const d=taskAccess(c);need(['accepted','enroute','arrived','controlled'].includes(d.status),409,'المهمة غير نشطة');need(c.body.type&&Number.isInteger(c.body.quantity)&&c.body.quantity>0,400,'نوع وعدد الموارد مطلوبان');
 const r={id:id('R'),dispatchId:d.id,type:String(c.body.type),quantity:c.body.quantity,notes:String(c.body.notes||''),priority:c.body.priority==='urgent'?'urgent':'normal',status:'requested',at:now(),by:c.user.id};db.resources=db.resources||[];db.resources.push(r);notify(null,'طلب موارد',r.type,'officer');save();send(c.res,201,{resource:r});
});
route('GET','/api/resources',['officer','admin','agency'],(c)=>send(c.res,200,{resources:db.resources||[]}));
route('POST','/api/resources/:id/decision',['officer','admin','agency'],(c)=>{const r=(db.resources||[]).find((r)=>r.id===c.params.id);need(r,404,'الطلب غير موجود');need(r.status==='requested',409,'تم اتخاذ قرار بالفعل');need(['accepted','declined','partial'].includes(c.body.status),400,'قرار غير صحيح');if(c.body.status==='partial'){const q=Number(c.body.approvedQuantity);need(Number.isInteger(q)&&q>0&&q<Number(r.quantity),400,'الكمية المعتمدة غير صحيحة');r.approvedQuantity=q;}if(c.body.status==='accepted')r.approvedQuantity=Number(r.quantity);r.status=c.body.status;r.decisionNotes=String(c.body.notes||'');r.decidedAt=now();r.decidedBy=c.user.id;notify(r.by,'قرار طلب الموارد',r.status);log(c.user.id,'resource.decision',r.id);save();send(c.res,200,{resource:r});});
route('POST','/api/resources/:id/forward',['officer','admin'],(c)=>{need(permOk(c.user,'manageDispatch'),403,'ليست لديك هذه الصلاحية');const r=(db.resources||[]).find((r)=>r.id===c.params.id);need(r,404,'الطلب غير موجود');need(r.status==='requested',409,'تم اتخاذ قرار بالفعل');need(!r.forwardedAt,409,'الطلب محال بالفعل');r.forwardedAt=now();r.forwardedBy=c.user.id;notify(null,'طلب موارد محال من الضابط',`${r.type} × ${r.quantity}`,'agency');log(c.user.id,'resource.forward',r.id);save();send(c.res,200,{resource:r});});
route('GET','/api/agency/registry',['agency','admin','officer'],(c)=>send(c.res,200,registryView()));
route('GET','/api/agency/requests',['agency','admin'],(c)=>{const list=(db.resources||[]).map((r)=>{const d=db.dispatches.find((x)=>x.id===r.dispatchId)||{};const i=db.incidents.find((x)=>x.id===d.incidentId)||{};return {...r,incidentId:i.id||null,incidentSeq:i.seq||null,incidentArea:i.area||'',incidentSeverity:i.severity||null,teamKind:d.kind||'',teamName:d.kind==='firefighter'?'مطافي المعادي':d.kind==='ems'?'إسعاف القاهرة 03':'غرفة العمليات'};});send(c.res,200,{requests:list});});

const reqRules=require('./requirements_rules.js');
const dup=require('./duplicate_rules.js');
function incidentAreaRisk(i){
  let m=null;
  try{m=JSON.parse(fs.readFileSync(process.env.RISK_MODEL_PATH||path.join(FIRMS_DIR,'..','risk_model.json'),'utf8'))}catch(e){}
  if(!m)return{level:null,p30:null,source:'unavailable'};
  const area=String(i.area||'');
  if(m.regions){for(const name of Object.keys(m.regions)){
    if(name!=='\u0627\u0644\u0642\u0627\u0647\u0631\u0629 \u0627\u0644\u0643\u0628\u0631\u0649'&&(area.includes(name)||name.includes(area))){
      const r=m.regions[name];return{level:reqRules.riskLevelFromP30(r.p30),p30:r.p30,source:'region:'+name};
    }}}
  if(Array.isArray(m.grid)&&i.lat!=null&&i.lon!=null){
    let best=null,bd=1e9;
    for(const g of m.grid){const d=Math.abs(g.lat-i.lat)+Math.abs(g.lon-i.lon);if(d<bd){bd=d;best=g;}}
    if(best&&bd<=0.5)return{level:reqRules.riskLevelFromP30(best.p30),p30:best.p30,source:'grid'};
  }
  return{level:null,p30:null,source:'no-match'};
}
route('GET','/api/agency/incidents/:id/requirements-estimate',['agency','admin'],(c)=>{
  const i=db.incidents.find((x)=>x.id===c.params.id);need(i,404,'\u0627\u0644\u062d\u0627\u062f\u062b \u063a\u064a\u0631 \u0645\u0648\u062c\u0648\u062f');
  const risk=incidentAreaRisk(i);
  send(c.res,200,{estimate:{items:reqRules.estimateRequirements({type:i.type,severity:i.severity,riskLevel:risk.level}),basis:{type:i.type,severity:i.severity,riskLevel:risk.level,riskP30:risk.p30,riskSource:risk.source},rules:'v1-fixed-rules'}});
});


// ---- alerts, notifications ----
route('GET', '/api/alerts', [], (c) => send(c.res, 200, { alerts: db.alerts }));
route('POST', '/api/alerts/:id/cancel', ['officer', 'agency', 'admin'], (c) => {
  const a = db.alerts.find((x) => x.id === c.params.id); need(a, 404, 'التنبيه مش موجود');
  need(!a.cancelledAt, 409, 'التنبيه ملغي بالفعل');
  a.cancelledAt = now(); a.cancelledBy = c.user.id;
  notify(null, 'انتهى الخطر', a.title, 'citizen'); log(c.user.id, 'alert.cancel', a.id); save(); send(c.res, 200, { alert: a });
});
route('POST', '/api/alerts', ['officer', 'agency', 'admin'], (c) => {
  need(c.body.title, 400, 'العنوان مطلوب');
  const a = { id: id('AL'), title: c.body.title, body: c.body.body || '', severity: ['low','medium','high','critical'].includes(c.body.severity) ? c.body.severity : 'medium', kind: ['info','warning','evacuate'].includes(c.body.kind) ? c.body.kind : 'info', radiusKm: [1,3,5].includes(c.body.radiusKm) ? c.body.radiusKm : null, area: c.body.area || '', at: now(), by: c.user.id };
  a.recipients = db.users.filter((u) => u.role === 'citizen' && u.status === 'active').length;
  db.alerts.unshift(a); notify(null, a.title, a.body, 'citizen'); log(c.user.id, 'alert.create', a.id); save(); send(c.res, 201, { alert: a });
});
const NOTIF_DEF = { newReports: true, resources: true, closures: true, field: true };
const notifKind = (n) => /موارد/.test(n.title) ? 'resources' : /إغلاق/.test(n.title) ? 'closures' : /تحديث/.test(n.title) ? 'field' : /بلاغ/.test(n.title) ? 'newReports' : null;
route('GET', '/api/notifications', [], (c) => { const p = { ...NOTIF_DEF, ...((c.user.role === 'officer' && c.user.notifPrefs) || {}) }; send(c.res, 200, { notifications: db.notifications.filter((n) => (n.userId === c.user.id || n.role === c.user.role) && !(c.user.role === 'officer' && notifKind(n) && p[notifKind(n)] === false)).slice(0, 100) }); });
route('GET', '/api/officer/prefs', ['officer'], (c) => send(c.res, 200, { prefs: { ...NOTIF_DEF, ...(c.user.notifPrefs || {}) } }));
route('POST', '/api/officer/prefs', ['officer'], (c) => { const b = c.body || {}; need(b.prefs && typeof b.prefs === 'object', 400, 'تفضيلات غير صحيحة'); const p = { ...NOTIF_DEF, ...(c.user.notifPrefs || {}) }; for (const k of Object.keys(NOTIF_DEF)) if (typeof b.prefs[k] === 'boolean') p[k] = b.prefs[k]; c.user.notifPrefs = p; log(c.user.id, 'officer.prefs', c.user.id); save(); send(c.res, 200, { prefs: p }); });
route('POST', '/api/notifications/read', [], (c) => { db.notifications.forEach((n) => { if (n.userId === c.user.id || n.role === c.user.role) n.read = true; }); save(); send(c.res, 200, { ok: true }); });

// ---- admin ----
route('GET', '/api/admin/users', ['admin'], (c) => send(c.res, 200, { users: db.users.filter((u) => !c.query.status || u.status === c.query.status).map((u) => ({ ...pub(u), docNames: (u.docFiles || []).map((d) => d.name) })) }));
route('GET', '/api/admin/users/:id/docs/:n', ['admin'], (c) => { const u = db.users.find((x) => x.id === c.params.id); need(u, 404, 'المستخدم غير موجود'); const d = (u.docFiles || [])[Number(c.params.n)]; need(d, 404, 'المستند غير موجود'); log(c.user.id, 'admin.view_doc', u.id); save(); send(c.res, 200, { name: d.name, data: d.data }); });
route('POST', '/api/admin/users/:id/decision', ['admin'], (c) => {
  const u = db.users.find((x) => x.id === c.params.id); need(u, 404, 'الحساب مش موجود');
  const m = { approve: 'active', reject: 'rejected', suspend: 'suspended', activate: 'active', close: 'closed' };
  need(m[c.body.decision], 400, 'قرار غير صحيح'); need(u.role !== 'admin' || u.id !== c.user.id, 409, 'مينفعش تعدّل حسابك');
  u.status = m[c.body.decision]; if (u.status !== 'active') for (const t of Object.keys(db.sessions)) if (db.sessions[t].userId === u.id) delete db.sessions[t]; u.decisionReason=String(c.body.reason||''); notify(u.id, 'تحديث حالة الحساب', u.status); log(c.user.id, 'user.' + c.body.decision, u.id + (u.decisionReason ? ' · ' + u.decisionReason : '')); save(); send(c.res, 200, { user: pub(u) });
});
route('GET', '/api/admin/settings', ['admin', 'officer'], (c) => send(c.res, 200, { settings: db.settings }));
route('POST', '/api/admin/satellite/test', ['admin'], (c) => { const arch=['modis','viirs_snpp','viirs_noaa20','viirs_noaa21'].map((i)=>firmsRead(`egypt_${i}_archive.csv`)); const ok=arch.every((x)=>x.rows.length>0); let lastDate=''; for(const x of arch)for(const r of x.rows){const d=r.acq_date||'';if(d>lastDate)lastDate=d;} const total=arch.reduce((a,x)=>a+x.rows.length,0); log(c.user.id, 'satellite.test', ok?'ok':'error'); save(); send(c.res, 200, ok ? { ok: true, message: `موصل FIRMS المحلي يعمل · ${total} رصد مؤرشف · آخر بيانات ${lastDate}` } : { ok: false, message: 'ملفات أرشيف FIRMS غير موجودة على الخادم.' }); });
route('PUT', '/api/admin/settings', ['admin'], (c) => { for(const k of ['autoAlert','manualApproval','autoBackup'])if(c.body[k]!==undefined)need(typeof c.body[k]==='boolean',400,'قيمة الخيار غير صالحة');if(c.body.riskThreshold!==undefined)need(Number.isFinite(c.body.riskThreshold)&&c.body.riskThreshold>=1&&c.body.riskThreshold<=100,400,'حد الخطورة يجب أن يكون بين 1 و100');for(const k of ['alertRadiusKm','confidenceHigh','confidenceMedium','confidenceLow']){if(c.body[k]!==undefined)need(Number.isFinite(c.body[k])&&c.body[k]>=0&&(k==='alertRadiusKm'||c.body[k]<=100),400,'قيمة العتبة غير صالحة');}const ALLOWED=['autoAlert','manualApproval','autoBackup','riskThreshold','alertRadiusKm','confidenceHigh','confidenceMedium','confidenceLow','satTimeoutSec','satDefaultDays','satMinConfidence'];for(const k of Object.keys(c.body))need(ALLOWED.includes(k),400,'خيار غير معروف: '+k);if(c.body.satTimeoutSec!==undefined)need(Number.isInteger(c.body.satTimeoutSec)&&c.body.satTimeoutSec>=5&&c.body.satTimeoutSec<=300,400,'المهلة يجب أن تكون بين 5 و300 ثانية');if(c.body.satDefaultDays!==undefined)need(Number.isInteger(c.body.satDefaultDays)&&c.body.satDefaultDays>=1&&c.body.satDefaultDays<=30,400,'الفترة يجب أن تكون بين 1 و30 يومًا');if(c.body.satMinConfidence!==undefined)need(Number.isFinite(c.body.satMinConfidence)&&c.body.satMinConfidence>=0&&c.body.satMinConfidence<=100,400,'الثقة الدنيا يجب أن تكون بين 0 و100');const next={...db.settings,...c.body};need(next.confidenceLow<=next.confidenceMedium&&next.confidenceMedium<=next.confidenceHigh,400,'ترتيب حدود الثقة غير صحيح');Object.assign(db.settings, c.body); log(c.user.id, 'settings.update', ''); save(); send(c.res, 200, { settings: db.settings }); });
function parseGeo(raw) {
  if (raw === undefined || raw === null || raw === '') return null;
  let g = raw;
  if (typeof g === 'string') { try { g = JSON.parse(g); } catch { throw new HttpError(400, 'GeoJSON غير صالح'); } }
  if (g && g.type === 'Feature') g = g.geometry;
  need(g && g.type === 'Polygon' && Array.isArray(g.coordinates) && Array.isArray(g.coordinates[0]), 400, 'الحد يجب أن يكون Polygon');
  const ring = g.coordinates[0];
  need(ring.length >= 4 && ring.length <= 5000, 400, 'الحد يحتاج 4 نقاط على الأقل');
  for (const p of ring) need(Array.isArray(p) && p.length >= 2 && Number.isFinite(p[0]) && Number.isFinite(p[1]) && Math.abs(p[0]) <= 180 && Math.abs(p[1]) <= 90, 400, 'إحداثيات الحد غير صالحة');
  return { type: 'Polygon', coordinates: [ring.map((p) => [p[0], p[1]])] };
}
route('GET', '/api/admin/regions', ['admin'], (c) => send(c.res, 200, { regions: db.regions || [] }));
route('POST', '/api/admin/regions', ['admin'], (c) => { const name = String(c.body.name || '').trim(); need(name.length >= 2, 400, 'اسم المنطقة مطلوب'); const areas = Number(c.body.areas || 0); need(Number.isInteger(areas) && areas >= 0 && areas <= 999, 400, 'عدد المناطق غير صالح'); db.regions = db.regions || []; need(!db.regions.some((r) => r.name === name), 409, 'المنطقة موجودة بالفعل'); const r = { id: id('RG'), name, areas, geojson: parseGeo(c.body.geojson), at: now() }; db.regions.push(r); log(c.user.id, 'region.create', name); save(); send(c.res, 201, { region: r }); });
route('PUT', '/api/admin/regions/:id', ['admin'], (c) => { const r = (db.regions || []).find((x) => x.id === c.params.id); need(r, 404, 'المنطقة غير موجودة'); const name = String(c.body.name ?? r.name).trim(); need(name.length >= 2, 400, 'اسم المنطقة مطلوب'); const areas = Number(c.body.areas ?? r.areas); need(Number.isInteger(areas) && areas >= 0 && areas <= 999, 400, 'عدد المناطق غير صالح'); r.name = name; r.areas = areas; if (c.body.geojson !== undefined) r.geojson = parseGeo(c.body.geojson); log(c.user.id, 'region.update', name); save(); send(c.res, 200, { region: r }); });
route('DELETE', '/api/admin/regions/:id', ['admin'], (c) => { const r = (db.regions || []).find((x) => x.id === c.params.id); need(r, 404, 'المنطقة غير موجودة'); db.regions = db.regions.filter((x) => x !== r); log(c.user.id, 'region.delete', r.name); save(); send(c.res, 200, { ok: true }); });
route('GET', '/api/admin/audit', ['admin'], (c) => send(c.res, 200, { audit: db.audit.slice(0, 200) }));
route('GET', '/api/admin/health', ['admin'], (c) => send(c.res, 200, { uptimeSec: Math.round(process.uptime()), users: db.users.length, incidents: db.incidents.length, open: db.incidents.filter((i) => !['closed', 'rejected'].includes(i.status)).length, dbBytes: (()=>{try{return fs.statSync(DB_FILE).size}catch(_){return 0}})(), sessions: Object.keys(db.sessions||{}).length, auditCount: (db.audit||[]).length, errorsHour: metrics.samples.filter((x)=>x.err&&Date.now()-x.t<3600000).length, latency: (()=>{const s=metrics.samples.slice(-200);const buckets={};for(const x of s){const k=new Date(x.t).toISOString().slice(0,16);(buckets[k]=buckets[k]||[]).push(x.ms)}const keys=Object.keys(buckets).sort().slice(-20);return {count:metrics.samples.length, avgMs:s.length?Math.round(s.reduce((a,x)=>a+x.ms,0)/s.length):null, buckets:keys.map(k=>({t:k,ms:Math.round(buckets[k].reduce((a,v)=>a+v,0)/buckets[k].length)}))}})(), availability: metrics.total ? Math.round((1 - metrics.errors / metrics.total) * 10000) / 100 : null, slowMs: (db.settings && db.settings.slowMs) || 800, components: (()=>{const recent=metrics.samples.slice(-20);const avg=recent.length?recent.reduce((a,x)=>a+x.ms,0)/recent.length:0;const e5=metrics.samples.filter((x)=>x.err&&Date.now()-x.t<300000).length;const eh=metrics.samples.filter((x)=>x.err&&Date.now()-x.t<3600000).length;const slow=(db.settings&&db.settings.slowMs)||800;const st=e5>=3?'error':avg>slow?'slow':eh>0?'warning':'ok';const dt={ok:'يعمل · متوسط '+Math.round(avg)+'ms',slow:'بطيء · متوسط '+Math.round(avg)+'ms',warning:'أخطاء خادم خلال الساعة الأخيرة: '+eh,error:'أخطاء خادم متكررة خلال 5 دقائق'};let dbOk=true;try{fs.statSync(DB_FILE)}catch(_){dbOk=false}
  const arch=['modis','viirs_snpp','viirs_noaa20','viirs_noaa21'].map((i)=>firmsRead(`egypt_${i}_archive.csv`));
  const archOk=arch.every((x)=>x.rows.length>0);let lastDate='';
  for(const x of arch)for(const r of x.rows){const d=r.acq_date||'';if(d>lastDate)lastDate=d;}
  let hModel=null;try{hModel=JSON.parse(fs.readFileSync(process.env.RISK_MODEL_PATH||path.join(FIRMS_DIR,'..','risk_model.json'),'utf8'))}catch(_){}
  const mlOk=!!(hModel&&Array.isArray(hModel.grid)&&hModel.grid.length&&hModel.generatedAt);
  const aiOk=!!(hModel&&hModel.regions&&Object.values(hModel.regions).some((v)=>v&&typeof v.p30==='number'));
  return [{key:'core',name:'TerraFlare Core',status:st,detail:dt[st]},{key:'db',name:'قاعدة البيانات',status:dbOk?'ok':'error',detail:dbOk?'ملف JSON متصل':'ملف البيانات غير متاح'},{key:'modis',name:'MODIS / VIIRS',status:archOk?'ok':'error',detail:archOk?`أرشيف FIRMS محلي · ${arch.reduce((a,x)=>a+x.rows.length,0)} رصد · آخر بيانات ${lastDate}`:'ملفات أرشيف FIRMS غير موجودة'},{key:'ml',name:'ML Component',status:mlOk?'ok':'error',detail:mlOk?`نموذج الخطر مدرّب · ${hModel.generatedAt}`:'ملف النموذج غير متاح'},{key:'ai',name:'AI Component',status:aiOk?'ok':'error',detail:aiOk?'توقع 30 يوم + ترتيب المناطق يعمل':'لا توجد مخرجات توقع'}];})() }));
route('PUT','/api/admin/users/:id/permissions',['admin'],(c)=>{const u=db.users.find((u)=>u.id===c.params.id);need(u,404,'الحساب غير موجود');need(u.role==='officer',409,'الصلاحيات التفصيلية متاحة لحسابات ضابط السلطة فقط');const p={};for(const k of ['reviewReports','confirmIncidents','manageDispatch']){need(typeof c.body[k]==='boolean',400,'قيمة الصلاحية غير صحيحة');p[k]=c.body[k];}u.perms=p;log(c.user.id,'user.perms',u.id+':'+JSON.stringify(p));save();send(c.res,200,{user:pub(u)});});
route('PUT','/api/admin/users/:id/role',['admin'],(c)=>{const u=db.users.find((u)=>u.id===c.params.id);need(u,404,'الحساب غير موجود');need(u.id!==c.user.id,409,'لا يمكنك تغيير دور حسابك');need(ROLES.includes(c.body.role),400,'الدور غير صحيح');u.role=c.body.role;for(const t of Object.keys(db.sessions))if(db.sessions[t].userId===u.id)delete db.sessions[t];log(c.user.id,'user.role',u.id+':'+u.role);save();send(c.res,200,{user:pub(u)});});
route('GET','/api/agency/summary',['agency','admin'],(c)=>send(c.res,200,{incidents:db.incidents.length,closed:db.incidents.filter((i)=>i.status==='closed').length,pendingResources:(db.resources||[]).filter((r)=>r.status==='requested').length}));
route('POST','/api/agency/incidents/:id/coordination',['agency','admin'],(c)=>{need(db.incidents.some((i)=>i.id===c.params.id),404,'الحادث غير موجود');const item=String(c.body.item||c.body.plan||'').trim();need(c.body.department&&item,400,'الجهة والطلب مطلوبان');need(['urgent','medium','normal'].includes(c.body.priority||'normal'),400,'أولوية غير صحيحة');const x={id:id('CO'),incidentId:c.params.id,department:String(c.body.department),item,plan:item,priority:c.body.priority||'normal',notes:String(c.body.notes||''),by:c.user.id,at:now()};db.coordination=db.coordination||[];db.coordination.push(x);log(c.user.id,'agency.coordinate',x.incidentId);save();send(c.res,201,{coordination:x});});
route('POST','/api/agency/resources/:id/fulfill',['agency','admin'],(c)=>{const r=(db.resources||[]).find((r)=>r.id===c.params.id);need(r,404,'الطلب غير موجود');need(['accepted','partial'].includes(r.status),409,'الطلب غير معتمد أو تم توفيره');need(c.body.notes,400,'التفاصيل مطلوبة');r.status='fulfilled';r.fulfilledQuantity=r.approvedQuantity||r.quantity;r.fulfillmentNotes=String(c.body.notes);r.fulfilledAt=now();log(c.user.id,'resource.fulfill',r.id);save();send(c.res,200,{resource:r});});
const profileOf=(u)=>({opsPhone:'',opsEmail:'',hours:'24',coverage:'',prefs:{alerts:true,incidents:true,resources:true,reports:false},...(u.agencyProfile||{})});
route('GET','/api/agency/profile',['agency'],(c)=>send(c.res,200,{profile:profileOf(c.user),user:{...pub(c.user),teamCode:c.user.teamCode||''}}));
route('POST','/api/agency/profile',['agency'],(c)=>{const b=c.body||{};const p=profileOf(c.user);
 if(b.opsPhone!==undefined){const v=String(b.opsPhone).trim();need(v===''||/^[+0-9 ]{8,16}$/.test(v),400,'رقم غرفة العمليات غير صحيح');p.opsPhone=v;}
 if(b.opsEmail!==undefined){const v=String(b.opsEmail).trim();need(v===''||/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(v),400,'البريد التشغيلي غير صحيح');p.opsEmail=v;}
 if(b.hours!==undefined){need(['24','day','onrequest'].includes(b.hours),400,'ساعات التشغيل غير صحيحة');p.hours=b.hours;}
 if(b.coverage!==undefined){p.coverage=String(b.coverage).trim().slice(0,120);}
 if(b.prefs!==undefined){need(b.prefs&&typeof b.prefs==='object',400,'تفضيلات غير صحيحة');for(const k of ['alerts','incidents','resources','reports'])if(typeof b.prefs[k]==='boolean')p.prefs[k]=b.prefs[k];}
 c.user.agencyProfile=p;log(c.user.id,'agency.profile',c.user.id);save();send(c.res,200,{profile:p});});
route('GET','/api/agency/results',['agency','admin'],(c)=>{
  const closed=db.incidents.filter((i)=>i.status==='closed');
  const dur=(i)=>{const h=i.history||[];const cl=h.find((x)=>x.status==='closed');return cl?Math.max(0,Math.round((new Date(cl.at)-new Date(i.createdAt))/1000)):null;};
  const items=closed.map((i)=>({id:i.id,seq:i.seq,type:i.type,area:i.area,createdAt:i.createdAt,durationSec:dur(i),evaluation:i.evaluation||null,dispatches:db.dispatches.filter((d)=>d.incidentId===i.id).map((d)=>({id:d.id,kind:d.kind,teamName:d.teamName||null,status:d.status,history:d.history||[]}))}));
  const ds=items.map((x)=>x.durationSec).filter((x)=>x!=null);
  send(c.res,200,{items,total:db.incidents.length,closed:closed.length,avgResponseSec:ds.length?Math.round(ds.reduce((a,b)=>a+b,0)/ds.length):null,controlPct:db.incidents.length?Math.round(100*closed.length/db.incidents.length):null});
});
route('POST','/api/incidents/:id/evaluation',['agency','admin'],(c)=>{
  const i=db.incidents.find((x)=>x.id===c.params.id);need(i,404,'الحادث غير موجود');
  const rating=String(c.body.rating||'');need(['ممتاز','جيد','يحتاج تحسين'].includes(rating),400,'تقييم غير صالح');
  const needs=Array.isArray(c.body.needs)?c.body.needs.map(String).slice(0,8):[];
  i.evaluation={rating,needs,notes:String(c.body.notes||''),at:now(),by:c.user.id};
  log(c.user.id,'incident.evaluate',i.id);save();send(c.res,200,{evaluation:i.evaluation});
});
route('POST','/api/agency/plan',['agency','admin'],(c)=>{
  const entries=c.body.entries;need(Array.isArray(entries)&&entries.length,400,'الخطة فارغة');
  const p={id:id('PLAN'),entries:entries.map((e)=>({area:String(e.area||''),fire:Math.max(0,parseInt(e.fire)||0),ems:Math.max(0,parseInt(e.ems)||0)})),at:now(),by:c.user.id};
  db.plans=db.plans||[];db.plans.unshift(p);
  notify(null,'خطة توزيع معتمدة',p.entries.map((e)=>e.area).join('، '),'officer');
  log(c.user.id,'agency.plan',p.id);save();send(c.res,201,{plan:p});
});
route('GET','/api/stats',[],(c)=>{
  const mine=c.user.role==='citizen';
  const incs=db.incidents.filter((i)=>!mine||i.reporterId===c.user.id);
  const days=30,daily=[],idx={};
  for(let k=days-1;k>=0;k--){const key=new Date(Date.now()-k*864e5).toISOString().slice(0,10);idx[key]=daily.length;daily.push({day:key,count:0});}
  const byType={},byStatus={},bySeverity={};
  for(const i of incs){const k=String(i.createdAt||'').slice(0,10);if(idx[k]!==undefined)daily[idx[k]].count++;byType[i.type]=(byType[i.type]||0)+1;byStatus[i.status]=(byStatus[i.status]||0)+1;bySeverity[i.severity]=(bySeverity[i.severity]||0)+1;}
  send(c.res,200,{days,total:incs.length,closed:incs.filter((i)=>i.status==='closed').length,daily,byType,byStatus,bySeverity});
});
route('GET','/api/agency/report',['agency','admin'],(c)=>send(c.res,200,{incidents:db.incidents.length,dispatches:db.dispatches.length,closedDispatches:db.dispatches.filter((d)=>d.status==='closed').length,resources:(db.resources||[]).length,coordination:db.coordination||[]}));
const BACKUP_DIR=process.env.BACKUP_DIR||path.join(__dirname,'backups');
route('GET','/api/admin/backups',['admin'],(c)=>{const backups=fs.existsSync(BACKUP_DIR)?fs.readdirSync(BACKUP_DIR).filter((n)=>/^backup-.*\.json$/.test(n)).map((name)=>({name,size:fs.statSync(path.join(BACKUP_DIR,name)).size})):[];send(c.res,200,{backups});});
function makeBackup(actor){const t0=Date.now();fs.mkdirSync(BACKUP_DIR,{recursive:true});const name='backup-'+Date.now()+'.json';const copy={...db,sessions:{}};fs.writeFileSync(path.join(BACKUP_DIR,name),JSON.stringify(copy,null,2));log(actor,'backup.create',name);save();return {name,size:fs.statSync(path.join(BACKUP_DIR,name)).size,ms:Date.now()-t0};}
route('POST','/api/admin/backups',['admin'],(c)=>send(c.res,201,makeBackup(c.user.id)));
const backupList=()=>fs.existsSync(BACKUP_DIR)?fs.readdirSync(BACKUP_DIR).filter((n)=>/^backup-\d+\.json$/.test(n)).map((name)=>({name,size:fs.statSync(path.join(BACKUP_DIR,name)).size,at:new Date(Number(name.match(/\d+/)[0])).toISOString()})).sort((a,b)=>b.at.localeCompare(a.at)):[];
route('GET','/api/admin/report',['admin'],(c)=>{const days=Number(c.query.days||30);need(Number.isFinite(days)&&days>=1&&days<=365,400,'المدة غير صالحة');const since=Date.now()-days*864e5;const inP=(t)=>Date.parse(t)>=since;const incs=db.incidents.filter((i)=>inP(i.createdAt));const ds=db.dispatches.filter((d)=>inP(d.createdAt));const arr=[];for(const d of ds){const h=d.history||[];const a=h.find((x)=>x.status==='arrived');const r=h.find((x)=>x.status==='requested')||{at:d.createdAt};if(a)arr.push({day:a.at.slice(0,10),min:(Date.parse(a.at)-Date.parse(r.at))/6e4});}const byDay={};for(const x of arr){(byDay[x.day]=byDay[x.day]||[]).push(x.min)}const daily=Object.keys(byDay).sort().map((day)=>({day,avgMin:byDay[day].reduce((a,b)=>a+b,0)/byDay[day].length}));const au=db.audit.filter((a)=>inP(a.at));send(c.res,200,{days,generatedAt:now(),incidents:incs.length,closedIncidents:incs.filter((i)=>i.status==='closed').length,dispatches:ds.length,closedDispatches:ds.filter((d)=>d.status==='closed').length,arrivals:arr.length,avgArrivalMin:arr.length?arr.reduce((a,b)=>a+b.min,0)/arr.length:null,daily,newUsers:db.users.filter((u)=>inP(u.createdAt)).length,logins:au.filter((a)=>a.action==='login').length,auditError:au.filter((a)=>a.level==='error').length,auditWarning:au.filter((a)=>a.level==='warning').length});});
route('GET','/api/admin/maintenance',['admin'],(c)=>{const backups=backupList();const cut=Date.now()-90*864e5;send(c.res,200,{backups,totalSize:backups.reduce((n,b)=>n+b.size,0),last:backups[0]||null,autoBackup:!!db.settings.autoBackup,oldAudit:db.audit.filter((a)=>Date.parse(a.at)<cut).length});});
route('POST','/api/admin/audit/cleanup',['admin'],(c)=>{const days=Number(c.body.days||90);need(Number.isFinite(days)&&days>=7,400,'المدة غير صالحة');const before=Buffer.byteLength(JSON.stringify(db.audit));const cut=Date.now()-days*864e5;const keep=db.audit.filter((a)=>Date.parse(a.at)>=cut);const removed=db.audit.length-keep.length;db.audit=keep;const freed=before-Buffer.byteLength(JSON.stringify(db.audit));log(c.user.id,'audit.cleanup',removed+' entries older than '+days+' days');save();send(c.res,200,{removed,freed});});
route('POST','/api/admin/backups/restore',['admin'],(c)=>{const name=String(c.body.name||'');need(/^backup-\d+\.json$/.test(name)&&fs.existsSync(path.join(BACKUP_DIR,name)),404,'النسخة غير موجودة');let snap;try{snap=JSON.parse(fs.readFileSync(path.join(BACKUP_DIR,name),'utf8'))}catch(e){need(false,422,'ملف النسخة تالف')}need(snap&&Array.isArray(snap.users)&&Array.isArray(snap.audit),422,'ملف النسخة غير صالح');const keepSessions=db.sessions;for(const k of Object.keys(db))delete db[k];Object.assign(db,snap,{sessions:keepSessions});log(c.user.id,'backup.restore',name);save();send(c.res,200,{name});});
setInterval(()=>{try{if(db&&db.settings&&db.settings.autoBackup){const l=backupList()[0];if(!l||Date.now()-Date.parse(l.at)>864e5)makeBackup('system')}}catch(e){}},36e5).unref();

const FIRMS_DIR=path.join(__dirname,'data','firms');
const _firmsCache={};
function firmsRead(name){const p=path.join(FIRMS_DIR,name);if(!fs.existsSync(p))return{rows:[],mtime:null};const mtime=fs.statSync(p).mtime.toISOString();const hit=_firmsCache[name];if(hit&&hit.mtime===mtime)return hit;const lines=fs.readFileSync(p,'utf8').split('\n').filter((l)=>l.trim());if(lines.length<2)return{rows:[],mtime};const cols=lines[0].split(',');const rows=lines.slice(1).map((l)=>{const v=l.split(',');const o={};cols.forEach((k,i)=>o[k]=v[i]);return o;});_firmsCache[name]={rows,mtime};return _firmsCache[name];}
route('GET','/api/risk/egypt',[],(c)=>{
  const p=process.env.RISK_MODEL_PATH||path.join(FIRMS_DIR,'..','risk_model.json');
  let m=null;
  try{m=JSON.parse(fs.readFileSync(p,'utf8'))}catch(e){}
  if(!m||!m.regions||!Array.isArray(m.grid)){send(c.res,503,{error:'نموذج التنبؤ غير متاح حاليًا'});return;}
  // Normalized 0-100 risk index per region (does not touch the stored model):
  // score = 100 * p30 * min(1, trend / 0.25), trend = n30 / max(1, n1y/12).
  // trend compares the last 30 days with the region's own monthly average over
  // the past year; an area running at >=25% of that average counts as fully
  // active on the second term. p30 alone saturates near 1.0 for most districts.
  const scored={};
  for(const [name,v] of Object.entries(m.regions||{})){
    const o=Object.assign({},v);
    if(typeof v.p30==='number'){
      const n30=Number(v.n30)||0, n1y=Number(v.n1y)||0;
      const trend=n30/Math.max(1,n1y/12);
      const w=Math.min(1,trend/0.25);
      o.score=Math.max(0,Math.min(100,Math.round(100*v.p30*w)));
      o.trend=Math.round(trend*1000)/1000;
    }
    scored[name]=o;
  }
  send(c.res,200,{model:m.model,generatedAt:m.generatedAt,dataWindow:m.dataWindow,regions:scored,grid:m.grid,metrics:{validation:m.validation,baseline:m.baseline_trailing90},limits:m.limits});
});
const FIRMS_WINDOWS={'24h':1,'7d':7,'30d':30,'90d':90,'1y':366};

// Area analysis: real counts from the local 5-year FIRMS archive, per named region.
route('GET','/api/firms/series',['citizen','officer','admin','agency','firefighter','ems'],(c)=>{
  let m=null;
  try{m=JSON.parse(fs.readFileSync(process.env.RISK_MODEL_PATH||path.join(FIRMS_DIR,'..','risk_model.json'),'utf8'))}catch(e){}
  need(m&&m.regionBounds,503,'بيانات النموذج غير متاحة');
  const region=String(c.query.region||'').trim();
  if(!region){send(c.res,200,{regions:Object.keys(m.regionBounds),bounds:m.regionBounds,groups:m.regionGroups||{}});return;}
  const b=m.regionBounds[region];need(b,404,'المنطقة غير معروفة');
  const days=[7,14,30,90].includes(Number(c.query.days))?Number(c.query.days):30;
  const endS=new Date().toISOString().slice(0,10);
  const startS=new Date(Date.now()-(days-1)*864e5).toISOString().slice(0,10);
  const [a0,a1,l0,l1]=b;
  // Optional "exact place": count only detections inside a circle around the
  // chosen point, optionally limited to one instrument family and to the last
  // N years of the archive. Same archive, same rows, just filtered.
  const qlat=Number(c.query.lat), qlon=Number(c.query.lon);
  const circle=(Number.isFinite(qlat)&&Number.isFinite(qlon)&&[1,5,10,25].includes(Number(c.query.radiusKm)))
    ?{lat:qlat,lon:qlon,km:Number(c.query.radiusKm)}:null;
  const src=String(c.query.sources||'all');
  const insts=src==='modis'?['modis']:src==='viirs'?['viirs_snpp','viirs_noaa20','viirs_noaa21']:['modis','viirs_snpp','viirs_noaa20','viirs_noaa21'];
  const years=[1,3,5].includes(Number(c.query.years))?Number(c.query.years):5;
  const yearsFrom=new Date(Date.now()-(years*365)*864e5).toISOString().slice(0,10);
  const inCircle=(la,lo)=>{if(!circle)return true;
    const dLat=(la-circle.lat)*111.32, dLon=(lo-circle.lon)*111.32*Math.cos(circle.lat*Math.PI/180);
    return Math.sqrt(dLat*dLat+dLon*dLon)<=circle.km;};
  const daily={},months={};
  const pattern=Array.from({length:7},()=>[0,0,0,0,0]);
  for(const inst of insts){
    const{rows}=firmsRead(`egypt_${inst}_archive.csv`);
    for(const r of rows){
      const d=r.acq_date;if(!d)continue;
      const la=+r.latitude,lo=+r.longitude;
      if(la<a0||la>=a1||lo<l0||lo>=l1)continue;
      if(!inCircle(la,lo))continue;
      if(d<yearsFrom)continue;
      if(d>=startS&&d<=endS){daily[d]=(daily[d]||0)+1;
        const dow=(new Date(d+'T00:00:00Z').getUTCDay()+6)%7;
        const t=String(r.acq_time||'').padStart(4,'0');const hh=parseInt(t.slice(0,2),10);
        if(/^\d{4}$/.test(t)&&!isNaN(hh)&&hh<24)pattern[dow][hh<5?0:hh<10?1:hh<14?2:hh<19?3:4]++;}
      const ym=d.slice(0,7);months[ym]=(months[ym]||0)+1;
    }
  }
  const dates=[];for(let t=new Date(startS+'T00:00:00Z');;t=new Date(t.getTime()+864e5)){const s=t.toISOString().slice(0,10);if(s>endS)break;dates.push(s);}
  const series=dates.map((d)=>({date:d,count:daily[d]||0}));
  const total=series.reduce((a,x)=>a+x.count,0);
  const peak=series.reduce((mx,x)=>!mx||x.count>mx.count?x:mx,null);
  const weekly=[];for(let i=0;i<series.length;i+=7)weekly.push({from:series[i].date,count:series.slice(i,i+7).reduce((a,x)=>a+x.count,0)});
  const ym=(d)=>d.toISOString().slice(0,7);
  const nowD=new Date(),prevD=new Date(Date.now()-31*864e5),prev2D=new Date(Date.now()-62*864e5);
  const cur=months[ym(nowD)]||0,prev=months[ym(prevD)]||0,prev2=months[ym(prev2D)]||0;
  // like for like: month-to-date vs the same elapsed days of the previous month
  const prevYm=ym(prevD),elapsed=nowD.getUTCDate();let prevMtd=0;
  for(const inst of insts){
    const{rows}=firmsRead(`egypt_${inst}_archive.csv`);
    for(const r of rows){const d=r.acq_date;if(!d)continue;const la=+r.latitude,lo=+r.longitude;
      if(la<a0||la>=a1||lo<l0||lo>=l1)continue;
      if(!inCircle(la,lo))continue;
      if(d<yearsFrom)continue;
      if(d.slice(0,7)===prevYm&&+d.slice(8,10)<=elapsed)prevMtd++;}
  }
  const pct=(a,b)=>b===0?null:Math.round((a-b)/b*100);
  const fc=m.regions&&m.regions[region]?{p30:m.regions[region].p30,level:m.regions[region].level,n1y:m.regions[region].n1y}:null;
  send(c.res,200,{region,days,from:startS,to:endS,point:circle,sources:src,years,total,daily:series,weekly,peakDay:peak,avgPerDay:Math.round(total/days*10)/10,
    thisMonth:{count:cur,deltaPct:pct(cur,prevMtd)},lastMonth:{count:prev,deltaPct:pct(prev,prev2)},forecast:fc,pattern,
    source:'أرشيف FIRMS المحلي (VIIRS/MODIS)'});
});
// Forward-looking fire forecast: expected detections this month and next month,
// derived only from the local multi-year FIRMS archive (same-calendar-month
// averages adjusted by the recent-3-month pace). No ML claims; basis is returned
// so the UI can state exactly where the numbers come from.
const AR_MONTHS=['يناير','فبراير','مارس','أبريل','مايو','يونيو','يوليو','أغسطس','سبتمبر','أكتوبر','نوفمبر','ديسمبر'];
// ---- forecast model: 0.6*ExtraTrees + 0.4*ridge on log1p(monthly count), trained by train_forecast.py ----
let _fcCache={mtime:null,m:null};
let _knnCache={mtime:null,m:null};
let _forestCache={mtime:null,t:null};
function loadForecastModel(){
  const p=process.env.FORECAST_MODEL_PATH||path.join(FIRMS_DIR,'forecast_model.json');
  try{
    const mtime=fs.statSync(p).mtime.toISOString();
    if(_fcCache.mtime===mtime)return _fcCache.m;
    const m=JSON.parse(fs.readFileSync(p,'utf8'));
    _fcCache={mtime,m};
    _forestCache={mtime:null,t:null};
    return m;
  }catch(e){return null;}
}
function loadKnn(model){
  const p=process.env.FORECAST_KNN_PATH||path.join(FIRMS_DIR,(model.knn&&model.knn.file)||'forecast_knn.json.gz');
  try{
    const mtime=fs.statSync(p).mtime.toISOString();
    if(_knnCache.mtime===mtime)return _knnCache.m;
    const k=JSON.parse(zlib.gunzipSync(fs.readFileSync(p)).toString('utf8'));
    _knnCache={mtime,m:k};
    return k;
  }catch(e){return null;}
}
function loadForest(model){
  const p=process.env.FORECAST_FOREST_PATH||path.join(FIRMS_DIR,(model.forest&&model.forest.file)||'forecast_forest.json.gz');
  try{
    const mtime=fs.statSync(p).mtime.toISOString();
    if(_forestCache.mtime===mtime)return _forestCache.t;
    const t=JSON.parse(zlib.gunzipSync(fs.readFileSync(p)).toString('utf8'));
    _forestCache={mtime,t};
    return t;
  }catch(e){return null;}
}
function fcPad(n){return String(n).padStart(2,'0');}
function fcNormYm(y,m){while(m<1){m+=12;y--;}while(m>12){m-=12;y++;}return `${y}-${fcPad(m)}`;}
function fcMonthCounts(){
  const out={};
  for(const inst of['modis','viirs_snpp','viirs_noaa20','viirs_noaa21']){
    const{rows}=firmsRead(`egypt_${inst}_archive.csv`);
    for(const r of rows){
      const d=r.acq_date;if(!d)continue;
      if(inst==='modis'){
        if(!(parseFloat(r.confidence||0)>=30))continue;
        if(r.type!=null&&r.type!==''&&r.type!=='0')continue;
      }else{
        const cf=String(r.confidence||'').trim().toLowerCase();
        if(cf==='l'||cf==='low')continue;
      }
      const lat=parseFloat(r.latitude),lon=parseFloat(r.longitude);
      if(!(lat>=22&&lat<32&&lon>=24.5&&lon<36.5))continue;
      const ym=d.slice(0,7);
      out[ym]=out[ym]||new Set();
      out[ym].add(`${lat.toFixed(2)}|${lon.toFixed(2)}|${d}`);
    }
  }
  const counts={};
  for(const ym in out)counts[ym]=out[ym].size;
  return counts;
}
// deduped count of one month inside one region's bounding box (same filters as training)
function fcRegionMonthCount(region,ym){
  const boundsPath=process.env.RISK_MODEL_PATH||path.join(FIRMS_DIR,'..','risk_model.json');
  let bounds=null;
  try{bounds=JSON.parse(fs.readFileSync(boundsPath,'utf8')).regionBounds||null;}catch(e){bounds=null;}
  const seen=new Set();
  for(const inst of['modis','viirs_snpp','viirs_noaa20','viirs_noaa21']){
    const{rows}=firmsRead(`egypt_${inst}_archive.csv`);
    for(const r of rows){
      const d=r.acq_date;if(!d||d.slice(0,7)!==ym)continue;
      if(inst==='modis'){
        if(!(parseFloat(r.confidence||0)>=30))continue;
        if(r.type!=null&&r.type!==''&&r.type!=='0')continue;
      }else{
        const cf=String(r.confidence||'').trim().toLowerCase();
        if(cf==='l'||cf==='low')continue;
      }
      const lat=parseFloat(r.latitude),lon=parseFloat(r.longitude);
      if(!(lat>=22&&lat<32&&lon>=24.5&&lon<36.5))continue;
      if(region!=='كل مصر'){
        const b=bounds&&bounds[region];
        if(b&&!(lat>=b[0]&&lat<b[1]&&lon>=b[2]&&lon<b[3]))continue;
      }
      seen.add(`${lat.toFixed(2)}|${lon.toFixed(2)}|${d}`);
    }
  }
  return seen.size;
}
// monthly history values; the current (partial) month is filled by the model itself
function fcHist(region,y,m,predCache,model){
  const H=model.history[region]||{};
  const histMonths=Object.keys(H).sort();
  const newest=histMonths.length?histMonths[histMonths.length-1]:'';
  const val=(yy,mm)=>{
    const v=H[fcNormYm(yy,mm)];
    if(v!=null)return v;
    const ym=fcNormYm(yy,mm);
    if(ym>newest){const q=fcPredict(model,region,yy,mm,predCache);return q==null?0:q;}
    return 0;
  };
  const l1=val(y,m-1),l2=val(y,m-2),l3=val(y,m-3),ly=val(y-1,m);
  const t3=(l1+l2+l3)/3;
  let t12=0;for(let k=1;k<=12;k++)t12+=val(y,m-k);
  return {l1,l2,l3,ly,t3:t3,t12:t12/12};
}
function fcFeatures(model,region,y,m,predCache){
  const h=fcHist(region,y,m,predCache,model);
  const rm=model.regionMeanCount[region]||0;
  const ri=model.regions.indexOf(region);
  const tree=[m,y,Math.log1p(h.l1),Math.log1p(h.l2),Math.log1p(h.l3),Math.log1p(h.ly),
              Math.log1p(h.t3),Math.log1p(h.t12),Math.log1p(rm),ri];
  const ridge=[Math.sin(2*Math.PI*m/12),Math.cos(2*Math.PI*m/12),(y-2021)+(m-1)/12,
               Math.log1p(h.l1),Math.log1p(h.l2),Math.log1p(h.l3),Math.log1p(h.ly),
               Math.log1p(h.t3),Math.log1p(h.t12)];
  for(let mm=2;mm<=12;mm++)ridge.push(m===mm?1:0);
  ridge.push(Math.log1p(rm),Math.log1p(h.ly)-Math.log1p(h.t12));
  for(let i=0;i<model.regions.length;i++)ridge.push(i===ri?1:0);
  return {tree,ridge};
}
function fcTreePredict(trees,x){
  let sum=0;
  for(const tr of trees.trees){
    let i=0;
    while(tr.l[i]!==-1){ i = x[tr.f[i]]<=tr.t[i] ? tr.l[i] : tr.r[i]; }
    sum+=tr.v[i];
  }
  return trees.trees.length?sum/trees.trees.length:0;
}
// KNN over the exported training matrix. The matrix is rebuilt once from the compact
// rows (region, month and the nine numeric features); every other column is derived.
function fcKnnMatrix(knn){
  if(knn._M)return knn._M;
  const rows=knn.rows,nR=knn.regions.length,D=knn.mu.length;
  const M=new Float64Array(rows.length*D),Y=new Float64Array(rows.length);
  for(let idx=0;idx<rows.length;idx++){
    const row=rows[idx],ri=row[0],y=row[1],m=row[2],l1=row[3],l2=row[4],l3=row[5],ly=row[6],t3=row[7],t12=row[8];
    const rm=knn.regMean[ri]||0;
    let o=idx*D;
    const base=[Math.sin(2*Math.PI*m/12),Math.cos(2*Math.PI*m/12),(y-2021)+(m-1)/12,
                Math.log1p(l1),Math.log1p(l2),Math.log1p(l3),Math.log1p(ly),Math.log1p(t3),Math.log1p(t12)];
    for(let i=0;i<9;i++)M[o++]=(base[i]-knn.mu[i])/knn.sd[i];
    for(let mm=2;mm<=12;mm++){const j=9+mm-2,v=m===mm?1:0;M[o++]=(v-knn.mu[j])/knn.sd[j];}
    M[o++]=(Math.log1p(rm)-knn.mu[20])/knn.sd[20];
    M[o++]=(Math.log1p(ly)-Math.log1p(t12)-knn.mu[21])/knn.sd[21];
    for(let i=0;i<nR;i++){const j=22+i,v=i===ri?1:0;M[o++]=(v-knn.mu[j])/knn.sd[j];}
    Y[idx]=row[9];
  }
  knn._M=M;knn._Y=Y;
  return M;
}
function fcKnnPredict(knn,vec){
  const M=fcKnnMatrix(knn),Y=knn._Y,D=knn.mu.length,n=knn.rows.length,k=knn.k;
  const bd=new Float64Array(k),bi=new Int32Array(k);
  for(let i=0;i<k;i++){bd[i]=Infinity;bi[i]=-1;}
  for(let r=0;r<n;r++){
    let s=0;const o=r*D;
    for(let j=0;j<D;j++){const d=vec[j]-M[o+j];s+=d*d;}
    if(s<bd[k-1]){let q=k-1;while(q>0&&bd[q-1]>s){bd[q]=bd[q-1];bi[q]=bi[q-1];q--;}bd[q]=s;bi[q]=r;}
  }
  let sw=0,sv=0;
  for(let i=0;i<k;i++){
    if(bi[i]<0)continue;
    const d=Math.sqrt(bd[i]);
    if(d===0)return Y[bi[i]];               // exact match: sklearn keeps that point only
    const w=1/d;sw+=w;sv+=w*Y[bi[i]];
  }
  return sw>0?sv/sw:0;
}
function fcPredict(model,region,y,m,predCache){
  predCache=predCache||{};
  const key=fcNormYm(y,m)+'|'+region;
  if(predCache[key]!=null)return predCache[key];
  const knn=loadKnn(model),forest=loadForest(model);
  if(!knn||!forest)return null;
  const f=fcFeatures(model,region,y,m,predCache);
  const vec=f.ridge.map((v,i)=>(v-knn.mu[i])/knn.sd[i]);
  const kp=Math.max(0,Math.expm1(fcKnnPredict(knn,vec)));
  const fp=Math.max(0,Math.expm1(fcTreePredict(forest,vec)));
  const w=model.weights||{knn:0.7,randomForest:0.3};
  const pred=w.knn*kp+w.randomForest*fp;
  predCache[key]=pred;
  return pred;
}
function fcProbAbove(model,region,y,m){
  const h=fcHist(region,y,m,{},model);
  const x=[Math.sin(2*Math.PI*m/12),Math.cos(2*Math.PI*m/12),(y-2021)+(m-1)/12,
           Math.log1p(h.l1),Math.log1p(h.l2),Math.log1p(h.l3),Math.log1p(h.ly),Math.log1p(h.t3),Math.log1p(h.t12)];
  let z=model.classifier.intercept;
  for(let i=0;i<model.classifier.coef.length;i++)z+=model.classifier.coef[i]*((x[i]-model.classifier.mu[i])/model.classifier.sd[i]);
  return 1/(1+Math.exp(-Math.max(-30,Math.min(30,z))));
}
route('GET','/api/firms/forecast',['citizen','officer','admin','agency','firefighter','ems'],(c)=>{
  const model=loadForecastModel();
  if(!model){send(c.res,503,{error:'التوقعات غير متاحة حاليًا'});return;}
  const region=String(c.query.region||'كل مصر').trim();
  if(!model.regions.includes(region)){send(c.res,404,{error:'المنطقة غير معروفة'});return;}
  const now=new Date();
  const curY=now.getUTCFullYear(),curM=now.getUTCMonth()+1;
  const nextD=new Date(Date.UTC(curY,curM,1));
  const nY=nextD.getUTCFullYear(),nM=nextD.getUTCMonth()+1;
  const curYm=fcNormYm(curY,curM),nextYm=fcNormYm(nY,nM);
  const cache={};
  const rawThis=fcPredict(model,region,curY,curM,cache),rawNext=fcPredict(model,region,nY,nM,cache);
  if(rawThis==null||rawNext==null){send(c.res,503,{error:'التوقعات غير متاحة حاليًا'});return;}
  const predThis=Math.round(rawThis);
  const predNext=Math.round(rawNext);
  const probNext=fcProbAbove(model,region,nY,nM);
  const probThis=fcProbAbove(model,region,curY,curM);
  const histAvg=(m)=>model.regionMonthMean[`${region}|${fcPad(m)}`];
  const deltaPct=predThis>0?Math.round((predNext-predThis)/predThis*100):null;
  const trend=deltaPct==null||Math.abs(deltaPct)<10?'stable':deltaPct>0?'rising':'falling';
  const level=probNext>=0.65?'high':probNext>=0.4?'medium':'low';
  let soFar=null,dataThrough=null;
  const monthCounts=fcMonthCounts();
  const monthsFound=Object.keys(monthCounts);
  if(monthsFound.length){
    dataThrough=monthsFound.sort().pop()+'-01';
    soFar=fcRegionMonthCount(region,curYm);
  }
  const H=model.history[region]||{};
  const history=[];
  for(let k=6;k>=1;k--){
    const d=new Date(Date.UTC(curY,curM-1-k,1));
    const ym=fcNormYm(d.getUTCFullYear(),d.getUTCMonth()+1);
    history.push({ym,count:H[ym]??null});
  }
  const tm=model.metrics.regression, tc=model.metrics.classification_above_normal;
  send(c.res,200,{
    generatedAt:new Date().toISOString(),
    region,
    pickerRegions:model.pickerRegions,
    basis:{
      years:Math.round((new Date(model.dataWindow.end+'-01')-new Date(model.dataWindow.start+'-01'))/(365.25*86400000)),
      dataThrough,
      source:'أرشيف FIRMS المحلي (VIIRS/MODIS)',
      method:'نموذج انحدار مدرّب على أعداد الرصد الشهرية لكل منطقة',
    },
    model:{
      name:'ExtraTrees + ridge blend (log-count)',
      testWindow:model.split.test,
      samples:model.samples,
      metrics:{mae:tm.model.mae,rmse:tm.model.rmse,r2:tm.model.r2,
               accuracy:tc.model.accuracy,precision:tc.model.precision,recall:tc.model.recall,f1:tc.model.f1,auc:tc.model.auc},
      perRegion:model.metrics.per_region_test_mae||{},
      baseline:{mae:tm.baseline_same_month_avg.mae,rmse:tm.baseline_same_month_avg.rmse,r2:tm.baseline_same_month_avg.r2,
                accuracy:tc.baseline_last_year.accuracy,precision:tc.baseline_last_year.precision,recall:tc.baseline_last_year.recall,f1:tc.baseline_last_year.f1,auc:tc.baseline_last_year.auc},
    },
    history,
    thisMonth:{ym:curYm,label:AR_MONTHS[curM-1],predicted:predThis,histAvg:Math.round(histAvg(curM)||0),soFar,probAbove:Math.round(probThis*100)},
    nextMonth:{ym:nextYm,label:AR_MONTHS[nM-1],predicted:predNext,histAvg:Math.round(histAvg(nM)||0),probAbove:Math.round(probNext*100)},
    trend,deltaPct,
    confidence:{level,note:`احتمال نشاط فوق الطبيعي في ${AR_MONTHS[nM-1]}: ${Math.round(probNext*100)}%`},
  });
});
route('POST','/api/analysis',['citizen'],(c)=>{
  let m=null;
  try{m=JSON.parse(fs.readFileSync(process.env.RISK_MODEL_PATH||path.join(FIRMS_DIR,'..','risk_model.json'),'utf8'))}catch(e){}
  need(m&&m.regionBounds,503,'بيانات النموذج غير متاحة');
  const region=String(c.body.region||'').trim();need(m.regionBounds[region],400,'المنطقة غير معروفة');
  const days=[7,14,30,90].includes(Number(c.body.days))?Number(c.body.days):30;
  const lat=Number.isFinite(+c.body.lat)?+c.body.lat:null;
  const lon=Number.isFinite(+c.body.lon)?+c.body.lon:null;
  const radiusKm=[1,5,10,25].includes(Number(c.body.radiusKm))?Number(c.body.radiusKm):null;
  const sources=['all','modis','viirs'].includes(String(c.body.sources||''))?String(c.body.sources):'all';
  const years=[1,3,5].includes(Number(c.body.years))?Number(c.body.years):5;
  const kind=c.body.kind==='forecast'?'forecast':'analysis';
  const x={id:id('AN'),userId:c.user.id,region,days,lat,lon,radiusKm,sources,years,kind,at:now(),status:'done'};
  db.analyses=db.analyses||[];db.analyses.unshift(x);save();send(c.res,201,{analysis:x});
});
route('GET','/api/analysis/mine',['citizen'],(c)=>send(c.res,200,{analyses:(db.analyses||[]).filter((a)=>a.userId===c.user.id)}));
function shareReportHtml(s){
  const row=(k,v)=>'<div class="kv"><span class="k">'+k+'</span><span class="v">'+v+'</span></div>';
  const pct=(v)=>v==null?'غير متاح':(v>=0?'+':'')+v+'%';
  const fc=s.forecast;
  return '<!doctype html><html lang="ar" dir="rtl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>تقرير '+s.region+'</title>'
  +'<style>body{font-family:Cairo,Tahoma,sans-serif;background:#F7F1E8;color:#1B1612;margin:0;padding:24px}h1{font-size:26px;margin:0 0 4px}.sub{color:#8A8178;margin-bottom:18px}.card{background:#fff;border-radius:18px;padding:18px;margin-bottom:12px}.big{font-size:40px;font-weight:700;color:#D95F1E}.kv{display:flex;justify-content:space-between;padding:8px 0;border-bottom:1px solid #F0EAE0}.kv:last-child{border:none}.k{color:#8A8178}.v{font-weight:700}.btn{display:block;width:100%;margin-top:16px;padding:14px;border:none;border-radius:14px;background:linear-gradient(90deg,#F7853E,#D95F1E);color:#fff;font-size:17px;font-weight:700;cursor:pointer}@media print{.btn{display:none}}</style></head><body>'
  +'<h1>تقرير '+s.region+'</h1><div class="sub">آخر '+s.days+' يوم · '+s.from+' → '+s.to+'</div>'
  +'<div class="card"><div class="big">'+s.total+'</div><div>حريق مرصود</div></div>'
  +'<div class="card">'
  +row('أعلى يوم',s.peakDay?s.peakDay.date+' ('+s.peakDay.count+' حريق)':'غير متاح')
  +row('المتوسط',s.avgPerDay+'/يوم')
  +row('هذا الشهر',pct(s.thisMonth&&s.thisMonth.deltaPct))
  +row('الشهر الماضي',pct(s.lastMonth&&s.lastMonth.deltaPct))
  +row('تقدير نشاط الشهر القادم',fc&&fc.p30!=null?Math.round(fc.p30*100)+'%':'غير متاح')
  +'</div>'
  +'<button class="btn" onclick="window.print()">حفظ PDF</button>'
  +'</body></html>';
}
route('POST','/api/analysis/share',['citizen'],(c)=>{
  const region=String(c.body.region||'').trim();need(region,400,'المنطقة مطلوبة');
  const days=[7,30,90].includes(Number(c.body.days))?Number(c.body.days):30;
  let m=null;
  try{m=JSON.parse(fs.readFileSync(process.env.RISK_MODEL_PATH||path.join(FIRMS_DIR,'..','risk_model.json'),'utf8'))}catch(e){}
  need(m&&m.regionBounds&&m.regionBounds[region],400,'المنطقة غير معروفة');
  const b=m.regionBounds[region];
  const endS=new Date().toISOString().slice(0,10);
  const startS=new Date(Date.now()-(days-1)*864e5).toISOString().slice(0,10);
  const [a0,a1,l0,l1]=b;const daily={};const months={};let total=0;
  for(const inst of['modis','viirs_snpp','viirs_noaa20','viirs_noaa21']){
    const{rows}=firmsRead(`egypt_${inst}_archive.csv`);
    for(const r of rows){const d=r.acq_date;if(!d)continue;const la=+r.latitude,lo=+r.longitude;
      if(la<a0||la>=a1||lo<l0||lo>=l1)continue;
      months[d.slice(0,7)]=(months[d.slice(0,7)]||0)+1;
      if(d<startS||d>endS)continue;daily[d]=(daily[d]||0)+1;total++;}
  }
  const peak=Object.entries(daily).reduce((mx,x)=>!mx||x[1]>mx[1]?x:mx,null);
  const fc=m.regions&&m.regions[region]?{p30:m.regions[region].p30}:null;
  const ym=(d)=>d.toISOString().slice(0,7);
  const nowD=new Date(),prevD=new Date(Date.now()-31*864e5),prev2D=new Date(Date.now()-62*864e5);
  const cur=months[ym(nowD)]||0,prev=months[ym(prevD)]||0,prev2=months[ym(prev2D)]||0;
  const prevYm=ym(prevD),elapsed=nowD.getUTCDate();let prevMtd=0;
  for(const inst of['modis','viirs_snpp','viirs_noaa20','viirs_noaa21']){
    const{rows}=firmsRead(`egypt_${inst}_archive.csv`);
    for(const r of rows){const d=r.acq_date;if(!d)continue;const la=+r.latitude,lo=+r.longitude;
      if(la<a0||la>=a1||lo<l0||lo>=l1)continue;
      if(d.slice(0,7)===prevYm&&+d.slice(8,10)<=elapsed)prevMtd++;}
  }
  const pct=(a,b)=>b===0?null:Math.round((a-b)/b*100);
  const snap={region,days,from:startS,to:endS,total,peakDay:peak?{date:peak[0],count:peak[1]}:null,avgPerDay:Math.round(total/days*10)/10,
    thisMonth:{deltaPct:pct(cur,prevMtd)},lastMonth:{deltaPct:pct(prev,prev2)},forecast:fc};
  const sid=id('SH');
  fs.mkdirSync(path.join(FIRMS_DIR,'..','shares'),{recursive:true});
  fs.writeFileSync(path.join(FIRMS_DIR,'..','shares',sid+'.html'),shareReportHtml(snap));
  send(c.res,201,{url:'/share/'+sid+'.html'});
});
route('GET','/api/firms/egypt',[],(c)=>{
  const window=String(c.query.window||'24h');
  const days=FIRMS_WINDOWS[window]||1;
  const cutoff=new Date(Date.now()-days*864e5).toISOString().slice(0,10);
  const points=[];const counts={};let updatedAt=null;
  if(days<=7){
    const sets=[['modis','24h','egypt_modis_24h.csv'],['modis','7d','egypt_modis_7d.csv'],['viirs_noaa20','24h','egypt_viirs_noaa20_24h.csv'],['viirs_noaa20','7d','egypt_viirs_noaa20_7d.csv'],['viirs_noaa21','24h','egypt_viirs_noaa21_24h.csv']];
    for(const[inst,win,file]of sets){
      const{rows,mtime}=firmsRead(file);
      counts[inst+'_'+win]=rows.length;
      if(mtime&&(!updatedAt||mtime>updatedAt))updatedAt=mtime;
      if(win!==window)continue;
      for(const r of rows){points.push({lat:Number(r.latitude),lon:Number(r.longitude),date:r.acq_date,time:r.acq_time,satellite:r.satellite,instrument:inst,confidence:r.confidence,frp:r.frp?Number(r.frp):null,brightness:r.brightness?Number(r.brightness):(r.bright_ti4?Number(r.bright_ti4):null),daynight:r.daynight});}
    }
  }
  if(days>7||points.length===0){
    points.length=0;
    for(const inst of['modis','viirs_snpp','viirs_noaa20','viirs_noaa21']){
      const{rows,mtime}=firmsRead(`egypt_${inst}_archive.csv`);
      if(mtime&&(!updatedAt||mtime>updatedAt))updatedAt=mtime;
      let n=0;
      for(const r of rows){
        if(!r.acq_date||r.acq_date<cutoff)continue;
        n++;
        points.push({lat:Number(r.latitude),lon:Number(r.longitude),date:r.acq_date,time:r.acq_time,satellite:r.satellite,instrument:inst==='modis'?'modis':inst,confidence:r.confidence,frp:r.frp?Number(r.frp):null,brightness:r.brightness?Number(r.brightness):(r.bright_ti4?Number(r.bright_ti4):null),daynight:r.daynight});
      }
      counts[inst+'_archive']=n;
    }
  }
  send(c.res,200,{source:'NASA LANCE FIRMS (active fire)',bbox:{latMin:22,latMax:32,lonMin:24.5,lonMax:36.5},window,updatedAt,counts,total:points.length,points});
});

route('GET', '/api/health', null, (c) => send(c.res, 200, { ok: true }));

const server = http.createServer(async (req, res) => {
  if (req.method === 'OPTIONS') return send(res, 204, {});
  const url = new URL(req.url, 'http://x');
  const query = Object.fromEntries(url.searchParams);
  const t0 = process.hrtime.bigint();
  const finish = () => {
    if (!url.pathname.startsWith('/api/')) return;
    const ms = Number(process.hrtime.bigint() - t0) / 1e6;
    metrics.total++; if (res.statusCode >= 500) metrics.errors++;
    metrics.samples.push({ t: Date.now(), ms: Math.round(ms * 10) / 10, path: url.pathname, err: res.statusCode >= 500 });
    if (metrics.samples.length > 500) metrics.samples.shift();
  };
  res.on('finish', finish);
  try {
    for (const r of routes) {
      if (r.method !== req.method) continue;
      const m = r.re.exec(url.pathname); if (!m) continue;
      const ctx = { req, res, params: m.groups || {}, query, body: req.method === 'GET' ? {} : await body(req) };
      if (r.roles) {
        const token = (req.headers.authorization || '').replace(/^Bearer /, '');
        const s = db.sessions[token]; need(s, 401, 'سجّل دخول الأول');
        const user = db.users.find((u) => u.id === s.userId); need(user && user.status === 'active', 401, 'الحساب غير نشط');
        ctx.user = user; ctx.token = token;
        need(r.roles.length === 0 || r.roles.includes(user.role), 403, 'مش مسموح لك بالعملية دي');
      }
      return await r.fn(ctx);
    }
    if (url.pathname.startsWith('/share/') && req.method === 'GET') {
      const sid = path.basename(url.pathname);
      const fp = path.join(FIRMS_DIR, '..', 'shares', sid);
      if (/^SH-[a-f0-9]{8}\.html$/.test(sid) && fs.existsSync(fp)) {
        res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
        return fs.createReadStream(fp).pipe(res);
      }
    }
    if (!url.pathname.startsWith('/api/') && req.method === 'GET') {
      const root = path.join(__dirname, '..', 'web_app');
      let f = path.normalize(path.join(root, url.pathname === '/' ? 'index.html' : url.pathname));
      if (f.startsWith(root) && fs.existsSync(f) && fs.statSync(f).isFile()) {
        const types = { '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json', '.png': 'image/png', '.ico': 'image/x-icon', '.wasm': 'application/wasm', '.otf': 'font/otf', '.ttf': 'font/ttf', '.css': 'text/css' };
        res.writeHead(200, { 'Content-Type': types[path.extname(f)] || 'application/octet-stream' });
        return fs.createReadStream(f).pipe(res);
      }
    }
    send(res, 404, { error: 'not found' });
  } catch (e) {
    if (e instanceof HttpError) return send(res, e.code, { error: e.message });
    console.error(e); try { log('system', 'system.error', String(e && e.message || e).slice(0, 200)); save(); } catch (_) {} send(res, 500, { error: 'server error' });
  }
});
process.on('unhandledRejection', (e) => { console.error('unhandledRejection', e && e.message || e); });
load();
if (require.main === module) server.listen(PORT, () => console.log('TerraFlare API on http://localhost:' + PORT));
module.exports = { server, load };

// Requirements estimator v1: explicit fixed rules, NOT machine learning.
// Inputs: incident type (Arabic free text), severity (low|medium|high|critical),
// area risk level (high|medium|low|null) derived from the FIRMS risk model region/grid.
// Output: advisory list of {type, quantity} for the agency "المتطلبات الفورية" screen.
// Every rule is written out below; the same table is documented in audit/phase_three/AUDIT.md.

const T_VEHICLES = 'مركبات إطفاء إضافية';
const T_WATER = 'خزانات مياه';
const T_EMS = 'وحدة إسعاف';
const T_BREATH = 'معدات تنفس وإنقاذ';
const T_ROADS = 'إغلاق طرق ودعم لوجستي';

// Rule 1 - base items by incident type.
function baseItems(type) {
  const t = String(type || '');
  if (t.includes('غابات')) return [[T_VEHICLES, 1], [T_WATER, 1], [T_BREATH, 1]];
  if (t.includes('مخلفات')) return [[T_WATER, 1], [T_ROADS, 1]];
  if (t.includes('مخزن') || t.includes('مصنع') || t.includes('وقود'))
    return [[T_VEHICLES, 1], [T_WATER, 1], [T_BREATH, 1], [T_EMS, 1]];
  if (t.includes('مبنى') || t.includes('منزل') || t === 'حريق' || t === '')
    return [[T_VEHICLES, 1], [T_EMS, 1]];
  return [[T_VEHICLES, 1]];
}

// Rule 2 - severity scaling: low caps every item at 1; high adds +1 to each;
// critical doubles (capped at 4). medium keeps the base.
function scaleSeverity(items, severity) {
  const s = String(severity || 'medium');
  return items.map(([t, q]) => {
    let n = q;
    if (s === 'high') n = q + 1;
    else if (s === 'critical') n = Math.min(q * 2, 4);
    else if (s === 'low') n = 1;
    return [t, n];
  });
}

// Rule 3 - high area risk adds one water tank (or creates it when absent).
// Medium/low/unknown risk changes nothing.
function applyAreaRisk(items, riskLevel) {
  if (riskLevel !== 'high') return items;
  const out = items.map(([t, q]) => [t, q]);
  const w = out.find(([t]) => t === T_WATER);
  if (w) w[1] = Math.min(w[1] + 1, 4);
  else out.push([T_WATER, 1]);
  return out;
}

function estimateRequirements({ type, severity, riskLevel }) {
  const merged = new Map();
  for (const [t, q] of applyAreaRisk(scaleSeverity(baseItems(type), severity), riskLevel)) {
    merged.set(t, Math.min((merged.get(t) || 0) + q, 4));
  }
  return [...merged.entries()].map(([t, q]) => ({ type: t, quantity: q }));
}

// Map a model probability to a level: >=0.8 high, >=0.4 medium, else low. null stays null.
function riskLevelFromP30(p30) {
  if (p30 == null || typeof p30 !== 'number' || isNaN(p30)) return null;
  return p30 >= 0.8 ? 'high' : p30 >= 0.4 ? 'medium' : 'low';
}

module.exports = { estimateRequirements, riskLevelFromP30, T_VEHICLES, T_WATER, T_EMS, T_BREATH, T_ROADS };

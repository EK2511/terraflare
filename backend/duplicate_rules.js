// Duplicate-report detection: explicit scoring over time + distance + Arabic text
// similarity. No training, no ML. The same table is documented in audit/phase_three/AUDIT.md.

// Arabic normalization: strip diacritics/tatweel, unify alef forms, ta marbuta -> ha,
// alef maqsura -> ya, drop punctuation; token Jaccard over area + type + notes.
function normArTokens(s) {
  const t = String(s || '')
    .replace(/[ً-ٟـ]/g, '')
    .replace(/[أإآٱ]/g, 'ا')
    .replace(/ة/g, 'ه')
    .replace(/ى/g, 'ي')
    .replace(/[\u060C\u061B\u061F\u0640]/g, ' ')
    .replace(/[^\u0600-\u06FFa-zA-Z0-9\s]/g, ' ');
  return new Set(t.split(/\s+/).filter((w) => w.length >= 2));
}
function jaccard(a, b) {
  if (!a.size || !b.size) return 0;
  let n = 0;
  for (const w of a) if (b.has(w)) n++;
  return n / (a.size + b.size - n);
}
function distMeters(lat1, lon1, lat2, lon2) {
  const R = 6371000, p = Math.PI / 180;
  const a = 0.5 - Math.cos((lat2 - lat1) * p) / 2 + Math.cos(lat1 * p) * Math.cos(lat2 * p) * (1 - Math.cos((lon2 - lon1) * p)) / 2;
  return 2 * R * Math.asin(Math.sqrt(a));
}

// Score one pair. Hard cut: distance over 3km is never a candidate.
// distScore: 1 at <=250m, 0 at >=3000m (linear between).
// timeScore: 1 within 60min, 0 at 7 days (linear between).
// textScore: token Jaccard of normalized area+type+notes.
// score = 100 * (0.5*dist + 0.2*time + 0.3*text). Candidate when score >= 50.
function scorePair(a, b) {
  if (![a.lat, a.lon, b.lat, b.lon].every((v) => Number.isFinite(v))) return null;
  const d = distMeters(a.lat, a.lon, b.lat, b.lon);
  if (d > 3000) return null;
  const ageMin = Math.abs(Date.parse(a.createdAt) - Date.parse(b.createdAt)) / 60000;
  const distScore = d <= 250 ? 1 : 1 - (d - 250) / 2750;
  const timeScore = ageMin <= 60 ? 1 : ageMin >= 10080 ? 0 : 1 - (ageMin - 60) / 10020;
  const ta = normArTokens(`${a.area} ${a.type} ${a.notes}`);
  const tb = normArTokens(`${b.area} ${b.type} ${b.notes}`);
  const textScore = jaccard(ta, tb);
  const score = Math.round(100 * (0.5 * distScore + 0.2 * timeScore + 0.3 * textScore));
  return { score, distanceM: Math.round(d), ageMin: Math.round(ageMin), textPct: Math.round(textScore * 100) };
}

// Candidates for a new report among open incidents, best first. score >= 50.
function duplicateCandidates(inc, open, limit = 3) {
  const out = [];
  for (const o of open) {
    if (o.id === inc.id) continue;
    const s = scorePair(inc, o);
    if (s && s.score >= 50) out.push({ id: o.id, seq: o.seq, ...s });
  }
  out.sort((a, b) => b.score - a.score);
  return out.slice(0, limit);
}

// Auto-flag (duplicateOf) is distance-bound only: a candidate within 250m.
// High scores farther away surface as candidates for the officer instead,
// because wrongly flagging a real separate fire as a duplicate is worse than
// a missed duplicate. Returns the chosen candidate or null.
function autoFlag(inc, open) {
  const c = duplicateCandidates(inc, open, 3);
  return c.find((x) => x.distanceM <= 250) || null;
}

module.exports = { normArTokens, jaccard, distMeters, scorePair, duplicateCandidates, autoFlag };

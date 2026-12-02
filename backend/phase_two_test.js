const {spawn}=require('child_process'),assert=require('assert'),fs=require('fs');
(async()=>{const db='/tmp/tf-phase2-'+Date.now()+'.json';const srv=spawn('node',[require('path').join(__dirname,'server.js')],{env:{...process.env,PORT:'8097',DB_FILE:db},stdio:'pipe'});try{await new Promise(r=>setTimeout(r,400));async function call(method,path,body,token){const r=await fetch('http://localhost:8097/api'+path,{method,headers:{'content-type':'application/json',...(token?{authorization:'Bearer '+token}:{})},body:body?JSON.stringify(body):undefined});return{status:r.status,...await r.json()}}
const tokens={};for(const [role,id,pw] of [['citizen','01012344821','Citizen#1234'],['officer','AO-2291','Officer#1234'],['firefighter','FD-MAADI-017','Fire#1234'],['ems','EMS-CAI-03','Ems#1234']]){tokens[role]=(await call('POST','/auth/login',{identifier:id,password:pw})).token;assert(tokens[role])}
const t=tokens;let r=await call('POST','/incidents',{lat:31,lon:32,area:'اختبار دورة الاستجابة',notes:'دخان تجريبي'},t.citizen);assert.equal(r.status,201);const id=r.incident.id;
assert.equal((await call('GET','/incidents?mine=1',null,t.citizen)).incidents.some(i=>i.id===id),true);
assert.equal((await call('POST',`/incidents/${id}/verify`,{decision:'request-info',reason:'وصف إضافي'},t.officer)).status,200);
assert.equal((await call('POST',`/incidents/${id}/updates`,{notes:'تفاصيل إضافية'},t.citizen)).status,200);
assert.equal((await call('POST',`/incidents/${id}/verify`,{decision:'confirm',severity:'high',confidence:90},t.officer)).status,200);
const tasks={};for(const kind of ['firefighter','ems']){const teams=(await call('GET','/teams?kind='+kind,null,t.officer)).teams;assert(teams.length);r=await call('POST',`/incidents/${id}/dispatch`,{kind,teamId:teams[0].id},t.officer);assert.equal(r.status,201);tasks[kind]=r.dispatch.id;assert.equal((await call('POST',`/incidents/${id}/dispatch`,{kind},t.officer)).status,409)}
assert.equal((await call('POST',`/dispatches/${tasks.ems}/status`,{status:'accepted'},t.firefighter)).status,403);
for(const kind of ['firefighter','ems']){const task=tasks[kind];assert.equal((await call('GET','/dispatches/'+task,null,t[kind])).status,200);for(const status of ['accepted','enroute','arrived'])assert.equal((await call('POST',`/dispatches/${task}/status`,{status,notes:'تحديث تجريبي'},t[kind])).status,200);
r=await call('POST',`/dispatches/${task}/updates`,{notes:'تحديث ميداني',injured:2,hospital:'مستشفى تجريبي'},t[kind]);assert.equal(r.status,200);
r=await call('POST',`/dispatches/${task}/resources`,{type:'معدات',quantity:2,notes:'احتياج تجريبي'},t[kind]);assert.equal(r.status,201);assert.equal((await call('POST',`/resources/${r.resource.id}/decision`,{status:'accepted',notes:'تمت الموافقة'},t.officer)).status,200);
assert.equal((await call('POST',`/dispatches/${task}/status`,{status:'controlled'},t[kind])).status,200);assert.equal((await call('POST',`/dispatches/${task}/status`,{status:'closed',notes:'التقرير النهائي'},t[kind])).status,200)}
assert.equal((await call('POST',`/incidents/${id}/closure`,{decision:'close',notes:'اعتماد إغلاق الحادث'},t.officer)).status,200);
r=await call('GET','/incidents/'+id,null,t.citizen);assert.equal(r.incident.status,'closed');assert(r.incident.updates.length>=3);
assert.equal((await call('POST','/alerts',{title:'تنبيه تجريبي',body:'تفاصيل',area:'القاهرة'},t.officer)).status,201);assert((await call('GET','/notifications',null,t.citizen)).notifications.length);
r=await call('POST','/areas',{name:'منطقة اختبار'},t.citizen);assert.equal(r.status,201);assert.equal((await call('DELETE','/areas/'+r.area.id,null,t.citizen)).status,200);
// --- duplicate-report detection: time + distance + Arabic text similarity ---
{
  const dupRules=require('./duplicate_rules.js');
  assert.equal(dupRules.jaccard(dupRules.normArTokens('المعادي شارع 9'),dupRules.normArTokens('المعادي، شارع ٩'.replace('٩','9'))),1,'arabic normalization: punctuation-insensitive match');
  assert.ok(dupRules.jaccard(dupRules.normArTokens('حريق منزل'),dupRules.normArTokens('حريق منزل'.replace('منزل','برج')))<1);
  assert.ok(dupRules.scorePair({lat:29.96,lon:31.25,createdAt:'2026-12-02T06:00:00Z'},{lat:29.97,lon:31.35,createdAt:'2026-12-02T06:00:00Z'})===null,'over 3km is never a candidate');
  // auto-flag is distance-bound: a high-scoring pair beyond 250m is a candidate, never an auto-flag
  const farButSimilar={id:'f1',seq:9,lat:29.9650,lon:31.2530,area:'المعادي شارع 9',type:'حريق',notes:'دخان كثيف',createdAt:'2026-12-02T06:01:00Z'};
  const nearNew={id:'n1',lat:29.9602,lon:31.2569,area:'المعادي، شارع 9',type:'حريق',notes:'دخان كثيف من الدور التاني',createdAt:'2026-12-02T06:00:00Z'};
  assert.ok(dupRules.scorePair(nearNew,farButSimilar).score>=50,'far-but-similar still scores as a candidate');
  assert.equal(dupRules.autoFlag(nearNew,[farButSimilar]),null,'no auto-flag beyond 250m even at high score');
  r=await call('POST','/incidents',{lat:29.9602,lon:31.2569,area:'المعادي، شارع 9',type:'حريق',notes:'دخان كثيف من الدور التاني'},t.citizen);assert.equal(r.status,201);const orig=r.incident.id;
  r=await call('POST','/incidents',{lat:29.9605,lon:31.2572,area:'المعادي شارع 9',type:'حريق',notes:'دخان من الدور التاني'},t.citizen);assert.equal(r.status,201);
  assert.equal(r.incident.duplicateOf,orig,'same spot + same wording + fresh -> auto-flagged');
  assert.equal(r.possibleDuplicate,true);
  assert.ok(r.duplicates.length>=1&&r.duplicates[0].score>=50&&r.duplicates[0].textPct>0,'candidate carries score and text overlap');
  const flagged=r.incident.id;
  r=await call('GET','/incidents/'+flagged,null,t.officer);assert.equal(r.status,200);
  assert.ok(r.duplicates.some((x)=>x.id===orig),'officer detail lists the candidate');
  assert.deepEqual((await call('GET','/incidents/'+flagged,null,t.citizen)).duplicates,[],'candidates are empty for citizens');
  // far apart in space: no candidate, no flag
  r=await call('POST','/incidents',{lat:30.10,lon:31.60,area:'التجمع الخامس',type:'حريق',notes:'دخان'},t.citizen);assert.equal(r.status,201);
  assert.equal(r.incident.duplicateOf,null);assert.equal(r.possibleDuplicate,false);assert.equal(r.duplicates.length,0);
  // same spot but old incident closed: no flag
  await call('POST',`/incidents/${flagged}/verify`,{decision:'separate'},t.officer);
  r=await call('POST',`/incidents/${flagged}/verify`,{decision:'reject',reason:'اختبار'},t.officer);assert.equal(r.status,200);
  r=await call('POST',`/incidents/${orig}/verify`,{decision:'reject',reason:'اختبار'},t.officer);assert.equal(r.status,200);
  r=await call('POST','/incidents',{lat:29.9603,lon:31.2570,area:'المعادي شارع 9',type:'حريق',notes:'دخان'},t.citizen);assert.equal(r.status,201);
  assert.ok(r.incident.duplicateOf!==orig&&r.incident.duplicateOf!==flagged,'rejected incidents are not duplicate sources');
  assert.ok(!(r.duplicates||[]).some((x)=>x.id===orig||x.id===flagged),'rejected incidents are not candidates');
}
console.log('PHASE TWO API LIFECYCLE PASSED: report, info request, verify, team assignment, role isolation, accept/enroute/arrive/control/close, updates, resources, alerts, saved areas, duplicate detection');
}finally{srv.kill();await new Promise(r=>srv.on('exit',r));if(fs.existsSync(db))fs.unlinkSync(db)}})().catch(e=>{console.error(e);process.exitCode=1});

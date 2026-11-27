const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const code = fs.readFileSync(path.join(__dirname, '../dist/app.js'), 'utf8');
const j = value => JSON.parse(JSON.stringify(value));
function setup() {
    const local = new Map(), session = new Map();
    let failKey = '';
    const ctx = { Date, Intl, URL, console, Math, Number, Array, Object, Set, Map, String, JSON, Blob, crypto: require('node:crypto').webcrypto,
        location: { hash: '#/signin' }, document: { getElementById: () => ({}), querySelector: () => null, documentElement: { classList: { toggle() { } } }, addEventListener() { } }, scrollTo() { }, addEventListener() { }, setTimeout, clearTimeout,
        localStorage: { getItem: k => local.get(k) || null, setItem: (k, v) => { if (failKey === k)
                throw Error('Storage quota exceeded'); local.set(k, v); }, removeItem: k => local.delete(k) },
        sessionStorage: { getItem: k => session.get(k) || null, setItem: (k, v) => session.set(k, v), removeItem: k => session.delete(k) },
        React: { createElement: () => null, Fragment: () => null }, ReactDOM: { render: () => null }, __RTG_DEV_MODE__: true };
    ctx.window = ctx;
    ctx.globalThis = ctx;
    vm.createContext(ctx);
    vm.runInContext(code, ctx);
    return { run: source => vm.runInContext(source, ctx), local, setFailKey: v => failKey = v };
}
function asUSC(run) { run("activateDevelopmentSession('usc-preview')"); }
function addUnused(run, id = 'v17-new-campus', name = 'Campus for deletion') {
    run(`(()=>{ db.campuses.push({id:${JSON.stringify(id)},name:${JSON.stringify(name)},city:'Mandaue City',jurisdictionId:'0731300000',levels:['College'],followers:8,active:true});persist() })()`);
}
function publishExternal(run, { levels = ['Graduate', 'College'], sector = ['private'], arrangement = 'full_suspension' } = {}) {
    return j(run(`(()=>{activateDevelopmentSession('cebu-city-lgu');db.announcements=[];const n=blankEditor();Object.assign(n,{id:'v17-external',title:'LGU suspension',details:'Official example',type:'Class suspension',reason:'Flooding',arrangement:${JSON.stringify(arrangement)},schoolSectors:${JSON.stringify(sector)},levels:${JSON.stringify(levels)},campusIds:[],jurisdictionId:'0730600000',effectiveFrom:phtAt(0,0),effectiveUntil:phtAt(1,0),classEffectiveFrom:phtAt(0,0),classEffectiveUntil:phtAt(1,0),window:'Custom',lifecycle:'published',publishedAt:new Date().toISOString(),scope:{kind:'lgu',organizationId:'cebu-city-lgu',jurisdictionId:'0730600000',schoolSectors:${JSON.stringify(sector)},levelIds:${JSON.stringify(levels)},deliveryMode:'All'}});db.announcements=[n];persist();return n.id})()`));
}
test('LGU row subtitle uses original ordered LGU levels, without multiplying campus-level pairs', () => {
    const { run } = setup();
    publishExternal(run, { levels: ['Graduate', 'College', 'Elementary'] });
    asUSC(run);
    const result = j(run("(()=>{const r=overviewRowsFor('Active').find(isExternalRow);return {scope:r.scope,issuer:r.issuer.name,matches:r.matchedPairs.map(p=>p.campusName+' / '+p.level),actions:r.allowedActions}})()"));
    assert.equal(result.scope, 'Elementary, College, Graduate');
    assert.equal(result.issuer, 'Cebu City Government');
    assert.equal(result.matches.length, 6);
    assert.deepEqual(result.actions, ['view']);
    assert.ok(!result.scope.includes('Talamban') && !result.scope.includes('Downtown'));
});
test('External Details retain authoritative original geographic scope and issuer', () => {
    const { run } = setup();
    publishExternal(run);
    asUSC(run);
    const result = j(run("(()=>{const r=overviewRowsFor('Active').find(isExternalRow);openExternalLGU(r.notice);return {scope:ui.externalScope,source:ui.externalNotice.orgId,modal:ui.modal.type}})()"));
    assert.equal(result.scope, 'Cebu City / Graduate, College');
    assert.equal(result.source, 'cebu-city-lgu');
    assert.equal(result.modal, 'lgu-detail');
});
test('School-owned announcement subtitles remain unchanged', () => {
    const { run } = setup();
    asUSC(run);
    assert.match(run('scopeText(db.announcements.find(n=>n.id===\'notice_suspension\'))'), /Talamban \/ College/);
});
test('Requesting delete opens the exact-name confirmation; cancellation makes no data change', () => {
    const { run } = setup();
    asUSC(run);
    addUnused(run);
    const before = j(run("({count:db.events.length,active:db.campuses.find(c=>c.id==='v17-new-campus').active})"));
    const modal = j(run("(()=>{requestDeleteCampus('v17-new-campus');return {title:ui.modal.title,message:ui.modal.message,label:ui.modal.actionLabel,safe:ui.modal.safeLabel}})()"));
    assert.equal(modal.title, 'Delete campus?');
    assert.match(modal.message, /Campus for deletion/);
    assert.equal(modal.label, 'Delete campus');
    assert.equal(modal.safe, 'Keep campus');
    run('dismissModal()');
    const after = j(run("({count:db.events.length,active:db.campuses.find(c=>c.id==='v17-new-campus').active})"));
    assert.deepEqual(after, before);
});
test('Confirmed deletion archives exactly once, persists, logs actor/id and retains historical names', () => {
    const { run } = setup();
    asUSC(run);
    addUnused(run);
    const result = j(run(`(()=>{db.announcements.push({...db.announcements[0],id:'v17-past',title:'Old record',type:'Class suspension',campusIds:['v17-new-campus'],lifecycle:'cancelled'});persist();requestDeleteCampus('v17-new-campus');const done=deleteCampus('v17-new-campus');return {done,campus:db.campuses.find(c=>c.id==='v17-new-campus'),record:db.announcements.find(n=>n.id==='v17-past'),last:db.events[0]}})()`));
    assert.equal(result.done, true);
    assert.equal(result.campus.active, false);
    assert.ok(result.campus.deletedAt);
    assert.equal(result.campus.deletedBy, 'Maria Santos');
    assert.equal(result.last.action, 'Deleted campus');
    assert.equal(result.last.recordId, 'v17-new-campus');
    assert.deepEqual(result.record.campusIds, ['v17-new-campus']);
    assert.match(run("scopeText(db.announcements.find(n=>n.id==='v17-past'))"), /Campus for deletion/);
    assert.equal(run("db.campuses.filter(c=>c.active).some(c=>c.id==='v17-new-campus')"), false);
    const loaded = j(run("loadWorkspaceStore('usc-preview').campuses.find(c=>c.id==='v17-new-campus')"));
    assert.equal(loaded.active, false);
    const events = run("db.events.filter(e=>e.action==='Deleted campus'&&e.recordId==='v17-new-campus').length");
    assert.equal(run("deleteCampus('v17-new-campus')"), false);
    assert.equal(run("db.events.filter(e=>e.action==='Deleted campus'&&e.recordId==='v17-new-campus').length"), events);
});
test('Deleting USC South does not recreate it at next load and does not activate historic South', () => {
    const { run } = setup();
    asUSC(run);
    run("(()=>{const st=loadWorkspaceStore('cebu-city-lgu');st.announcements=[];localStorage.setItem(ORG_KEY_PREFIX+'cebu-city-lgu',JSON.stringify(st))})()");
    const val = j(run("(()=>{requestDeleteCampus('usc-south-higher-ed-v16');const ok=deleteCampus('usc-south-higher-ed-v16');const after=loadWorkspaceStore('usc-preview');return {ok,active:after.campuses.filter(c=>c.active).map(c=>c.name),archived:after.campuses.find(c=>c.id==='usc-south'),south:after.campuses.find(c=>c.id==='usc-south-higher-ed-v16')}})()"));
    assert.equal(val.ok, true);
    assert.deepEqual(val.active, ['Talamban', 'Downtown']);
    assert.equal(val.south.active, false);
    assert.equal(val.archived.active, false);
    const second = j(run("loadWorkspaceStore('usc-preview').campuses.filter(c=>c.id==='usc-south-higher-ed-v16')"));
    assert.equal(second.length, 1);
    assert.equal(second[0].active, false);
});
test('Active published status-changing own notice blocks deletion, with link to own announcement', () => {
    const { run } = setup();
    asUSC(run);
    // A deterministic active notice, independent from fixture dates.
    const ret = j(run("(()=>{const base=cloneNotice(db.announcements.find(n=>n.id==='notice_suspension'));Object.assign(base,{id:'v17-own-active',type:'Class suspension',arrangement:'full_suspension',lifecycle:'published',campusIds:['usc-talamban'],effectiveFrom:new Date(Date.now()-3600000).toISOString(),effectiveUntil:new Date(Date.now()+3600000).toISOString()});db.announcements=[base];persist();requestDeleteCampus('usc-talamban');return {modal:ui.modal.type,msg:ui.modal.message,noticeId:ui.modal.noticeId,active:db.campuses.find(c=>c.id==='usc-talamban').active}})()"));
    assert.equal(ret.modal, 'campus-delete-blocked');
    assert.match(ret.msg, /active or scheduled announcement/);
    assert.equal(ret.noticeId, 'v17-own-active');
    assert.equal(ret.active, true);
});
test('Scheduled unpublished school instruction blocks campus deletion', () => {
    const { run } = setup();
    asUSC(run);
    const ret = j(run("(()=>{db.announcements=[{...db.announcements[0],id:'v17-own-sched',type:'Resumption',lifecycle:'scheduled',campusIds:['usc-downtown'],publishAt:new Date(Date.now()+3600000).toISOString()}];persist();requestDeleteCampus('usc-downtown');return [ui.modal.type,db.campuses.find(c=>c.id==='usc-downtown').active]})()"));
    assert.deepEqual(ret, ['campus-delete-blocked', true]);
});
test('Current LGU full suspension prevents campus deletion without modifying LGU notice', () => {
    const { run } = setup();
    publishExternal(run, { levels: ['College'] });
    asUSC(run);
    const val = j(run("(()=>{requestDeleteCampus('usc-south-higher-ed-v16');return {type:ui.modal.type,ext:ui.modal.externalNoticeId,active:db.campuses.find(c=>c.id==='usc-south-higher-ed-v16').active}})()"));
    assert.equal(val.type, 'campus-delete-blocked');
    assert.equal(val.ext, 'v17-external');
    assert.equal(val.active, true);
});
test('Nonmatching public-sector LGU notice does not block private USC unused campus', () => {
    const { run } = setup();
    publishExternal(run, { sector: ['public'] });
    asUSC(run);
    addUnused(run);
    const outcome = j(run("(()=>{requestDeleteCampus('v17-new-campus');return {type:ui.modal.type,done:deleteCampus('v17-new-campus')}})()"));
    assert.equal(outcome.type, 'confirm');
    assert.equal(outcome.done, true);
});
test('New announcement selecting deleted campus fails Review even with other valid campus', () => {
    const { run } = setup();
    asUSC(run);
    addUnused(run);
    run("deleteCampus('v17-new-campus')");
    const values = j(run("(()=>{const n=blankEditor();n.title='Title';n.details='Body';n.campusIds=['v17-new-campus','usc-downtown'];n.levels=['College'];return validateEditor(n)})()"));
    assert.match(values.campuses, /no longer available/);
});
test('Deleting campus rolls back when localStorage save fails and never logs success', () => {
    const { run, setFailKey } = setup();
    asUSC(run);
    addUnused(run);
    run("requestDeleteCampus('v17-new-campus')");
    const before = j(run("({campuses:db.campuses.map(c=>[c.id,c.active]),events:db.events.map(e=>e.id)})"));
    setFailKey('rtg_admin_dev_org_v1_2_usc-preview');
    assert.equal(run("deleteCampus('v17-new-campus')"), false);
    const after = j(run("({campuses:db.campuses.map(c=>[c.id,c.active]),events:db.events.map(e=>e.id)})"));
    assert.deepEqual(after, before);
});
test('Recheck current saved store at Delete confirm prevents stale campus deletion', () => {
    const { run } = setup();
    asUSC(run);
    addUnused(run);
    run("requestDeleteCampus('v17-new-campus')");
    const result = j(run("(()=>{const saved=loadWorkspaceStore('usc-preview');saved.announcements.push({...saved.announcements[0],id:'v17-new-notice',type:'Class suspension',lifecycle:'scheduled',campusIds:['v17-new-campus']});localStorage.setItem(ORG_KEY_PREFIX+'usc-preview',JSON.stringify(saved));const ok=deleteCampus('v17-new-campus');return {ok,dialog:ui.modal.type,active:db.campuses.find(c=>c.id==='v17-new-campus').active}})()"));
    assert.equal(result.ok, false);
    assert.equal(result.dialog, 'campus-delete-blocked');
    assert.equal(result.active, true);
});
test('School cannot delete a campus belonging to another school by guessed ID', () => {
    const { run } = setup();
    asUSC(run);
    const result = j(run("(()=>{requestDeleteCampus('ctu-cebu-main');return {exists:db.campuses.some(c=>c.id==='ctu-cebu-main'),dialog:ui.modal?.type}})()"));
    assert.equal(result.exists, false);
    assert.notEqual(result.dialog, 'confirm');
});
test('LGU and System Administrator cannot use campus deletion action by injected ID', () => {
    const { run } = setup();
    assert.equal(run("(()=>{activateDevelopmentSession('cebu-city-lgu');return deleteCampus('usc-south-higher-ed-v16')})()"), false);
    assert.equal(run("(()=>{activateDevelopmentSession('system');return deleteCampus('usc-south-higher-ed-v16')})()"), false);
});
test('A deleted campus name may be reused only with a new distinct ID, never reviving the old one', () => {
    const { run } = setup();
    asUSC(run);
    addUnused(run, 'v17-retire', 'West Annex');
    const result = j(run("(()=>{deleteCampus('v17-retire');addCampus('West Annex','0731300000',['Graduate']);const campuses=db.campuses.filter(c=>c.name==='West Annex');return {old:campuses.find(c=>c.id==='v17-retire'),newCampus:campuses.find(c=>c.id!=='v17-retire')}})()"));
    assert.equal(result.old.active, false);
    assert.equal(result.newCampus.active, true);
    assert.notEqual(result.newCampus.id, 'v17-retire');
});
test('A published future-effective school status-changing notice blocks campus deletion', () => {
    const { run } = setup();
    asUSC(run);
    addUnused(run);
    const result = j(run("(()=>{const from=new Date(Date.now()+86400000).toISOString(),to=new Date(Date.now()+2*86400000).toISOString();const n={...db.announcements[0],id:'v17-future',type:'Class suspension',lifecycle:'published',campusIds:['v17-new-campus'],effectiveFrom:from,effectiveUntil:to,classEffectiveFrom:from,classEffectiveUntil:to};db.announcements=[n];persist();requestDeleteCampus('v17-new-campus');return {type:ui.modal.type,active:db.campuses.find(c=>c.id==='v17-new-campus').active}})()"));
    assert.equal(result.type, 'campus-delete-blocked');
    assert.equal(result.active, true);
});

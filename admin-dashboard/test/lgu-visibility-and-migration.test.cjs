const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const code = fs.readFileSync(path.join(__dirname, '../dist/app.js'), 'utf8');
const j = x => JSON.parse(JSON.stringify(x));
function setup() {
    const local = new Map(), session = new Map(), listeners = {};
    const ctx = { Date, Intl, URL, console, Math, Number, Array, Object, Set, Map, String, JSON, Blob, crypto: require('node:crypto').webcrypto,
        location: { hash: '#/signin' }, document: { getElementById: () => ({}), querySelector: () => null, documentElement: { classList: { toggle() { } } }, addEventListener() { } }, scrollTo() { }, addEventListener(name, fn) { listeners[name] = fn; }, setTimeout, clearTimeout,
        localStorage: { getItem: k => local.get(k) || null, setItem: (k, v) => local.set(k, v), removeItem: k => local.delete(k) },
        sessionStorage: { getItem: k => session.get(k) || null, setItem: (k, v) => session.set(k, v), removeItem: k => session.delete(k) },
        React: { createElement: () => null, Fragment: () => null }, ReactDOM: { render: () => null }, __RTG_DEV_MODE__: true };
    ctx.window = ctx;
    ctx.globalThis = ctx;
    vm.createContext(ctx);
    vm.runInContext(code, ctx);
    const run = s => vm.runInContext(s, ctx);
    return { run, local, session, listeners };
}
function publishLGU(run, { sectors = ['private'], levels = ['College'], arrangement = 'full_suspension', start = 'phtAt(0,0)', end = 'phtAt(1,0)', title = 'LGU notice', jurisdiction = null, scheduled = false } = {}) {
    return j(run(`(()=>{activateDevelopmentSession('cebu-city-lgu');db.announcements=[];persist();ui.editor=blankEditor();Object.assign(ui.editor,{title:${JSON.stringify(title)},details:'Official LGU instruction',reason:'Heavy rain',type:'Class suspension',levels:${JSON.stringify(levels)},schoolSectors:${JSON.stringify(sectors)},arrangement:${JSON.stringify(arrangement)},effectiveFrom:${start},effectiveUntil:${end},classEffectiveFrom:${start},classEffectiveUntil:${end},window:'Whole day',publishAt:${scheduled ? 'phtAt(1,9)' : "''"},jurisdictionId:${JSON.stringify(jurisdiction)}||'0730600000'});previewReview();let reviewed=ui.modal?.type;if(reviewed==='review')confirmReview();return {reviewed,after:ui.modal?.type,notice:db.announcements.find(n=>n.title===${JSON.stringify(title)})?.id,storeLength:db.announcements.length}})()`));
}
function visible(run, org = 'usc-preview', tab = 'Active') {
    return j(run(`(()=>{activateDevelopmentSession('${org}');return overviewRowsFor('${tab}').filter(isExternalRow).map(r=>({id:r.notice.id,org:r.issuer.name,scope:r.scope,action:r.allowedActions,mode:r.notice.arrangement,startsLater:r.startsLater}))})()`));
}
test('USC fresh fixture has Talamban, Downtown, South as College/Graduate; archived IDs preserved', () => {
    const { run } = setup();
    const result = j(run(`(()=>{activateDevelopmentSession('usc-preview');return db.campuses.map(c=>({id:c.id,name:c.name,levels:c.levels,active:c.active,followers:c.followers}))})()`));
    const act = result.filter(x => x.active);
    assert.deepEqual(act.map(x => x.name), ['Talamban', 'Downtown', 'South']);
    assert.ok(act.every(x => x.levels.join(',') === 'College,Graduate'));
    assert.ok(result.some(x => x.id === 'usc-south' && !x.active));
    assert.ok(result.some(x => x.id === 'usc-north' && !x.active));
    assert.equal(result.find(x => x.name === 'South').followers, 0);
});
test('Existing USC v1.5 record migrates exactly once without rewriting historical scopes/audit', () => {
    const { run, local } = setup();
    run(`(()=>{const old=initialStore();old.campuses=old.campuses.filter(x=>x.id!=='usc-south-higher-ed-v16');old.campuses.find(c=>c.id==='usc-downtown').levels=['Junior High','College'];old.announcements.push({...old.announcements[0],id:'historic-south',campusIds:['usc-south']});localStorage.setItem(ORG_KEY_PREFIX+'usc-preview',JSON.stringify(old));})()`);
    const first = j(run(`(()=>{const st=loadWorkspaceStore('usc-preview');return {campuses:st.campuses,notices:st.announcements,version:st.fixtureMigrationVersion,events:st.events.length}})()`));
    const second = j(run(`(()=>{const st=loadWorkspaceStore('usc-preview');return {campuses:st.campuses,notices:st.announcements,version:st.fixtureMigrationVersion,events:st.events.length}})()`));
    assert.equal(first.version, 16);
    assert.deepEqual(first, second);
    assert.deepEqual(first.campuses.filter(c => c.active).map(c => c.name), ['Talamban', 'Downtown', 'South']);
    assert.deepEqual(first.notices.find(n => n.id === 'historic-south').campusIds, ['usc-south']);
    assert.equal(local.has('rtg_admin_dev_org_v1_2_usc-preview'), true);
});
test('CTU fresh and saved names are clean, public and stable under Main Campus ID', () => {
    const { run } = setup();
    const first = j(run(`(()=>{activateDevelopmentSession('ctu-cebu-fixture');return {org:platform.organizations.find(o=>o.id==='ctu-cebu-fixture'),campus:db.campuses[0]}})()`));
    assert.equal(first.org.name, 'Cebu Technological University');
    assert.equal(first.org.schoolSector, 'public');
    assert.equal(first.campus.name, 'Main Campus');
    assert.equal(first.campus.id, 'ctu-cebu-main');
    const migrated = j(run(`(()=>{const old=seedCTUStore();old.campuses[0].name='Cebu City campus (fixture)';localStorage.setItem(ORG_KEY_PREFIX+'ctu-cebu-fixture',JSON.stringify(old));const st=loadWorkspaceStore('ctu-cebu-fixture');return [st.campuses[0].name,st.campuses[0].id,loadWorkspaceStore('ctu-cebu-fixture').campuses[0].name]})()`));
    assert.deepEqual(migrated, ['Main Campus', 'ctu-cebu-main', 'Main Campus']);
});
test('LGU creates private College notice and School Overview shows same notice View-only; CTU does not', () => {
    const { run } = setup();
    const pub = publishLGU(run, { title: 'Private College now' });
    assert.equal(pub.reviewed, 'review');
    assert.ok(pub.notice);
    const usc = visible(run);
    const ctu = visible(run, 'ctu-cebu-fixture');
    assert.equal(usc.length, 1);
    assert.equal(usc[0].id, pub.notice);
    assert.equal(usc[0].org, 'Cebu City Government');
    assert.deepEqual(usc[0].action, ['view']);
    assert.equal(ctu.length, 0);
});
test('LGU public-only College notice appears in CTU, not USC', () => { const { run } = setup(); publishLGU(run, { sectors: ['public'] }); assert.equal(visible(run, 'usc-preview').length, 0); assert.equal(visible(run, 'ctu-cebu-fixture').length, 1); });
test('Both sectors College+Graduate visible once each per school, not duplicated per three USC campuses', () => { const { run } = setup(); publishLGU(run, { sectors: ['public', 'private'], levels: ['College', 'Graduate'] }); const u = visible(run), c = visible(run, 'ctu-cebu-fixture'); assert.equal(u.length, 1); assert.equal(c.length, 1); assert.equal(u[0].scope, 'College, Graduate'); });
test('Junior High/SHS notices are absent from both university overviews', () => { const { run } = setup(); publishLGU(run, { sectors: ['public', 'private'], levels: ['Junior High', 'Senior High'] }); assert.equal(visible(run).length, 0); assert.equal(visible(run, 'ctu-cebu-fixture').length, 0); });
test('Wrong canonical city and missing classification do not produce a visible match', () => { const { run } = setup(); publishLGU(run, {}); run(`(()=>{activateDevelopmentSession('usc-preview');db.campuses.forEach(c=>{c.jurisdictionId='0731300000'});persist()})()`); assert.equal(visible(run).length, 0); });
test('Online asynchronous LGU class instruction is visible without Full suspension label', () => { const { run } = setup(); publishLGU(run, { arrangement: 'online_asynchronous' }); const r = visible(run); assert.equal(r.length, 1); assert.equal(r[0].mode, 'online_asynchronous'); });
test('Published future-effective notice is only in Scheduled; unpublished scheduled publication is hidden', () => {
    const { run } = setup();
    publishLGU(run, { start: 'phtAt(1,0)', end: 'phtAt(2,0)', title: 'Tomorrow' });
    assert.equal(visible(run).length, 0);
    assert.equal(visible(run, 'usc-preview', 'Scheduled').length, 1);
    publishLGU(run, { start: 'phtAt(1,0)', end: 'phtAt(2,0)', title: 'Unpublished', scheduled: true });
    assert.equal(visible(run, 'usc-preview', 'Scheduled').length, 0);
});
test('Cancelled external notice disappears from all school Overview tabs and management/history', () => {
    const { run } = setup();
    const pub = publishLGU(run, {});
    assert.equal(visible(run).length, 1);
    run(`(()=>{activateDevelopmentSession('cebu-city-lgu');cancelAnnouncement('${pub.notice}')})()`);
    assert.equal(visible(run).length, 0);
    assert.equal(visible(run, 'usc-preview', 'Scheduled').length, 0);
    assert.equal(run(`db.announcements.some(n=>n.orgId==='cebu-city-lgu')`), false);
});
test('School cannot edit or cancel external LGU record even when record ID is injected', () => {
    const { run } = setup();
    const pub = publishLGU(run, {});
    const result = j(run(`(()=>{activateDevelopmentSession('usc-preview');const external=loadWorkspaceStore('cebu-city-lgu').announcements.find(n=>n.id==='${pub.notice}');const before=db.announcements.length;startEditor(external);const cancelled=cancelAnnouncement(external.id);return {route,editorId:ui.editingId,cancelled,size:db.announcements.length,before}})()`));
    assert.equal(result.cancelled, false);
    assert.equal(result.before, result.size);
    assert.notEqual(result.editorId, pub.notice);
});
test('A published emergency, weather or general notice never enters external class rows', () => {
    const { run } = setup();
    publishLGU(run, {});
    const result = j(run(`(()=>{const st=loadWorkspaceStore('cebu-city-lgu');st.announcements[0].type='Weather advisory';localStorage.setItem(ORG_KEY_PREFIX+'cebu-city-lgu',JSON.stringify(st));return applicableLGUNotices().length})()`));
    assert.equal(result, 0);
});
test('External View detail is read-only and requires school applicability', () => {
    const { run } = setup();
    const pub = publishLGU(run, {});
    const r = j(run(`(()=>{activateDevelopmentSession('usc-preview');const target=loadWorkspaceStore('cebu-city-lgu').announcements.find(n=>n.id==='${pub.notice}');openExternalLGU(target);return {modal:ui.modal?.type,scope:ui.externalScope,org:ui.externalNotice.orgId}})()`));
    assert.equal(r.modal, 'lgu-detail');
    assert.equal(r.org, 'cebu-city-lgu');
    assert.match(r.scope, /Cebu City \/ College/);
});
test('More than four external matching notices remain in Overview (no silent truncation)', () => {
    const { run } = setup();
    const count = run(`(()=>{activateDevelopmentSession('usc-preview');const st=loadWorkspaceStore('cebu-city-lgu');const base=st.announcements[0];st.announcements=Array.from({length:6},(_,i)=>({...base,id:'notice-extra-'+i,title:'Extra '+i,schoolSectors:['private'],scope:{...base.scope,schoolSectors:['private']},arrangement:'full_suspension',type:'Class suspension',lifecycle:'published',effectiveFrom:phtAt(0,0),effectiveUntil:phtAt(1,0)}));localStorage.setItem(ORG_KEY_PREFIX+'cebu-city-lgu',JSON.stringify(st));return overviewRowsFor('Active').filter(isExternalRow).length})()`);
    assert.equal(count, 6);
});
test('Scope formatter uses actual LGU source and issuer city, not logged in School campus', () => { const { run } = setup(); publishLGU(run, {}); assert.match(run(`(()=>{activateDevelopmentSession('usc-preview');return scopeText(loadWorkspaceStore('cebu-city-lgu').announcements[0])})()`), /Cebu City/); });
test('Conflict copy names the actual LGU and keeps unresolved decision blocked', () => {
    const { run } = setup();
    const result = j(run(`(()=>{activateDevelopmentSession('usc-preview');const c=db.campuses[0];const e=blankEditor();e.title='Test';e.details='Test';e.campusIds=[c.id];e.levels=['College'];e.arrangement='online_asynchronous';e.type='Class suspension';e.effectiveFrom=phtAt(1,0);e.effectiveUntil=phtAt(2,0);const lgu=loadWorkspaceStore('cebu-city-lgu').announcements[0];lgu.lifecycle='published';lgu.schoolSectors=['private'];lgu.arrangement='online_synchronous';lgu.effectiveFrom=e.effectiveFrom;lgu.effectiveUntil=e.effectiveUntil;const d=evaluateConflict({candidate:e,issuer:platform.organizations.find(o=>o.id===db.organization.id),campuses:db.campuses,ownNotices:[],lguNotices:[lgu],organizations:platform.organizations});return {outcome:d.outcome,message:d.message}})()`));
    assert.equal(result.outcome, 'UNRESOLVED_POLICY');
    assert.match(result.message, /Cebu City Government/);
    assert.doesNotMatch(result.message, /approved rule before publishing/);
});

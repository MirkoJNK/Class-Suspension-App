const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const code = fs.readFileSync(path.join(__dirname, '../dist/app.js'), 'utf8');
function env(role = 'school') {
    const local = new Map(), session = new Map();
    const context = { Date, Intl, URL, console, Math, Number, Array, Object, Set, Map, String, JSON, Blob, crypto: require('node:crypto').webcrypto,
        location: { hash: '#/signin' }, document: { getElementById: () => ({}), querySelector: () => null }, scrollTo() { }, addEventListener() { },
        setTimeout, clearTimeout, localStorage: { getItem: k => local.get(k) || null, setItem: (k, v) => local.set(k, v) }, sessionStorage: { getItem: k => session.get(k) || null, setItem: (k, v) => session.set(k, v) },
        React: { createElement: () => null, Fragment: () => null }, ReactDOM: { render: () => null }, __RTG_DEV_MODE__: true };
    context.window = context;
    context.globalThis = context;
    vm.createContext(context);
    vm.runInContext(code, context);
    const run = x => vm.runInContext(x, context);
    run(`activateDevelopmentSession('${role === 'system' ? 'system' : role === 'lgu' ? 'cebu-city-lgu' : 'usc-preview'}')`);
    return { run, local, session };
}
const cast = x => JSON.parse(JSON.stringify(x));
test('Suspension and resumption arrangement options are exact and distinct', () => {
    const { run } = env();
    assert.deepEqual(cast(run('arrangementOptions("Class suspension").map(x=>x.label)')), ['Online asynchronous', 'Online synchronous', 'Full suspension']);
    assert.deepEqual(cast(run('arrangementOptions("Resumption").map(x=>x.label)')), ['Face-to-face', 'Online asynchronous', 'Online synchronous']);
    for (const type of ['Emergency', 'Weather advisory', 'General notice'])
        assert.equal(run(`arrangementOptions(${JSON.stringify(type)}).length`), 0);
});
test('Changing types never leaks a suspended arrangement or stale class-effective time', () => {
    const { run } = env();
    const r = run(`(()=>{ui.editor=blankEditor();ui.editor.arrangement='full_suspension';const title='Test';ui.editor.title=title;ui.editor.levels=['College'];changeNoticeType('Resumption');const resum=ui.editor.arrangement;changeNoticeType('Emergency');const info={arrangement:ui.editor.arrangement,effective:ui.editor.effectiveFrom,window:ui.editor.window,scope:ui.editor.levels[0],title:ui.editor.title};changeNoticeType('Class suspension');return {resum,info,classArr:ui.editor.arrangement}})()`);
    assert.equal(r.resum, undefined);
    assert.equal(r.info.arrangement, undefined);
    assert.equal(r.info.effective, '');
    assert.equal(r.info.window, '');
    assert.equal(r.info.scope, 'College');
    assert.equal(r.info.title, 'Test');
    assert.equal(r.classArr, 'online_asynchronous');
});
test('Informational notice validation ignores hidden arrangement and class dates', () => {
    const { run } = env();
    for (const type of ['Emergency', 'Weather advisory', 'General notice']) {
        const r = run(`(()=>{const n=blankEditor();n.type=${JSON.stringify(type)};n.title='Notice';n.details='Information';n.campusIds=['usc-talamban'];n.levels=['College'];n.arrangement=undefined;n.mode='BAD';n.effectiveFrom='';n.effectiveUntil='';n.classEffectiveFrom='';n.classEffectiveUntil='';n.reason='${type === 'General notice' ? '' : 'Heavy rain'}';return validateEditor(n)})()`);
        assert.equal(r.arrangement, undefined);
        assert.equal(r.effective, undefined);
        assert.equal(r.mode, undefined);
        assert.equal(r.reason, undefined);
    }
});
test('Only class notice uses a validated time interval and class arrangement', () => {
    const { run } = env();
    const r = run(`(()=>{const n=blankEditor();n.campusIds=['usc-talamban'];n.levels=['College'];n.title='Notice';n.details='Details';n.arrangement='face_to_face';const invalid=validateEditor(n).arrangement;n.arrangement='full_suspension';n.effectiveUntil=new Date(Date.parse(n.effectiveFrom)-1).toISOString();const dates=validateEditor(n).effective;return {invalid,dates}})()`);
    assert.match(r.invalid, /arrangement/);
    assert.match(r.dates, /after/);
});
test('Whole-day helper uses a PHT date, next day exclusive boundary', () => {
    const { run } = env();
    const r = run(`(()=>{const p=wholeDayPeriod('2026-11-26');return {from:p.from,to:p.to,diff:Date.parse(p.to)-Date.parse(p.from),pht:localPHT(p.from)}})()`);
    assert.equal(r.diff, 86400000);
    assert.equal(r.pht.slice(0, 16), '2026-11-26T00:00');
});
test('Legacy AM window editing keeps the original exact effective instants', () => {
    const { run } = env();
    const r = run(`(()=>{const n=cloneNotice(db.announcements.find(x=>x.id==='notice_suspension'));n.window='AM only';n.effectiveFrom='2026-11-26T01:00:00.000Z';n.effectiveUntil='2026-11-26T04:30:00.000Z';n.lifecycle='draft';db.announcements=db.announcements.map(x=>x.id===n.id?n:x);persist();startEditor(n);return {window:ui.editor.window,from:ui.editor.effectiveFrom,to:ui.editor.effectiveUntil}})()`);
    assert.equal(r.window, 'Custom');
    assert.equal(r.from, '2026-11-26T01:00:00.000Z');
    assert.equal(r.to, '2026-11-26T04:30:00.000Z');
});
test('Published informational notices can be current without fabricated class interval', () => {
    const { run } = env();
    const r = run(`(()=>{const n=blankEditor();changeNoticeType('Emergency');n.type='Emergency';n.modelVersion=3;n.lifecycle='published';n.effectiveFrom='';n.effectiveUntil='';const before=noticeStatus(n);const active=activeNotices(n);n.lifecycle='cancelled';return {before,active,after:noticeStatus(n),afterActive:activeNotices(n)}})()`);
    assert.equal(r.before, 'Active');
    assert.equal(r.active, true);
    assert.equal(r.after, 'Cancelled');
    assert.equal(r.afterActive, false);
});
test('Future-effective published notices remain discoverable in full Scheduled tab', () => {
    const { run } = env();
    const r = run(`(()=>{const n=db.announcements.find(x=>x.id==='notice_future');return {life:n.lifecycle,status:noticeStatus(n),inScheduled:filteredNotices('Scheduled',true).some(x=>x.id===n.id),inAll:filteredNotices('All',true).some(x=>x.id===n.id)}})()`);
    assert.equal(r.life, 'published');
    assert.equal(r.status, 'Scheduled');
    assert.equal(r.inScheduled, true);
    assert.equal(r.inAll, true);
});
test('New asynchronous suspension is not treated as a full governing suspension', () => {
    const { run } = env();
    const r = run(`(()=>{const n=blankEditor();n.type='Class suspension';n.lifecycle='published';n.levels=['College'];n.campusIds=['usc-talamban'];const campus=db.campuses[0];const async=matchingSuspension(n,'school',campus,'College','Face-to-face',phtAt(0,12));n.arrangement='full_suspension';const full=matchingSuspension(n,'school',campus,'College','Face-to-face',phtAt(0,12));return {async,full}})()`);
    assert.equal(r.async, false);
    assert.equal(r.full, true);
});
test('Super Admin creates short name and preserves official organization name', () => {
    const { run } = env('system');
    const r = run(`(()=>{initOrgForm();ui.orgName='Mandaue City College';ui.orgShortName='MCC Official';ui.orgEmail='mcc@sample.ph';ui.orgOwner='Institution Administrator';ui.orgSector='private';const val=validateOrganization();commitOrganization();const org=platform.organizations.find(x=>x.name==='Mandaue City College');return {val,name:org?.name,short:org?.displayName,status:org?.status,verified:org?.verified}})()`);
    assert.equal(r.val, '');
    assert.equal(r.name, 'Mandaue City College');
    assert.equal(r.short, 'MCC Official');
    assert.equal(r.status, 'pending');
    assert.equal(r.verified, false);
});
test('Short name edit persists without changing organization identity', () => {
    const { run } = env('system');
    const r = run(`(()=>{const orig=platform.organizations.find(x=>x.id==='usc-preview');initOrgForm(orig);ui.orgShortName='USC Main';commitOrganization();const item=platform.organizations.find(x=>x.id==='usc-preview');return {id:item.id,name:item.name,short:item.displayName,verified:item.verified}})()`);
    assert.equal(r.id, 'usc-preview');
    assert.equal(r.name, 'University of San Carlos');
    assert.equal(r.short, 'USC Main');
    assert.equal(r.verified, true);
});
test('Missing, overlong and duplicate short names are rejected', () => {
    const { run } = env('system');
    const r = run(`(()=>{initOrgForm();ui.orgName='Distinct School';ui.orgOwner='New Admin';ui.orgEmail='new@school.ph';ui.orgShortName='';const empty=validateOrganization();ui.orgShortName='x'.repeat(41);const long=validateOrganization();ui.orgShortName='USC Official';const duplicate=validateOrganization();return {empty,long,duplicate}})()`);
    assert.match(r.empty, /short name/);
    assert.match(r.long, /40/);
    assert.match(r.duplicate, /already in use/);
});
test('Suspending/reactivating keeps verification provenance', () => {
    const { run } = env('system');
    const r = run(`(()=>{const before=platform.organizations.find(x=>x.id==='usc-preview');changeOrgStatus(before.id,'suspended');const paused=platform.organizations.find(x=>x.id===before.id);const a={status:paused.status,verified:paused.verified,verificationStatus:paused.verificationStatus,accountStatus:paused.accountStatus};changeOrgStatus(before.id,'pending');const b=platform.organizations.find(x=>x.id===before.id);return {a,b:{status:b.status,verified:b.verified,verificationStatus:b.verificationStatus,accountStatus:b.accountStatus}}})()`);
    assert.deepEqual(cast(r.a), { status: 'suspended', verified: true, verificationStatus: 'verified', accountStatus: 'suspended' });
    assert.deepEqual(cast(r.b), { status: 'verified', verified: true, verificationStatus: 'verified', accountStatus: 'active' });
});
test('Unverified organization stays unverified after suspension/reactivation', () => {
    const { run } = env('system');
    const r = run(`(()=>{initOrgForm();ui.orgName='Test Org';ui.orgShortName='Test Org';ui.orgOwner='Test Owner';ui.orgEmail='owner@test.org';ui.orgSector='private';commitOrganization();const org=platform.organizations.find(x=>x.name==='Test Org');changeOrgStatus(org.id,'suspended');changeOrgStatus(org.id,'pending');const result=platform.organizations.find(x=>x.id===org.id);return {status:result.status,verified:result.verified}})()`);
    assert.equal(r.status, 'pending');
    assert.equal(r.verified, false);
});
test('Editing notice creates previous-value snapshot rather than overwriting history', () => {
    const { run } = env();
    const r = run(`(()=>{const old=db.announcements.find(x=>x.id==='notice_suspension');startEditor(old);changeNoticeType('Resumption');ui.editor.title='A new resumption';const lgu=loadWorkspaceStore('cebu-city-lgu');lgu.announcements=[];localStorage.setItem(ORG_KEY_PREFIX+'cebu-city-lgu',JSON.stringify(lgu));previewReview();confirmReview();const n=db.announcements.find(x=>x.id===old.id);const prev=n.revisions.at(-1).previousSnapshot;return {version:n.version,type:n.type,oldType:prev.type,mode:prev.mode,from:prev.effectiveFrom}})()`);
    assert.equal(r.type, 'Resumption');
    assert.equal(r.oldType, 'Class suspension');
    assert.ok(r.mode);
    assert.ok(r.from);
});
test('Legacy informational notice retains its original recorded end time after edit', () => {
    const { run } = env();
    const r = run(`(()=>{const old=db.announcements.find(x=>x.id==='notice_emergency');const before=old.effectiveUntil;startEditor(old);ui.editor.title='Updated emergency';previewReview();confirmReview();const updated=db.announcements.find(x=>x.id===old.id);return {before,after:updated.effectiveUntil,legacy:updated.legacyInfoWindow,model:updated.modelVersion}})()`);
    assert.equal(r.after, r.before);
    assert.equal(r.legacy, true);
    assert.equal(r.model, 4);
});
test('LGU informational notice does not require a campus or class period', () => {
    const { run } = env('lgu');
    const r = run(`(()=>{const n=blankEditor();n.type='Weather advisory';n.title='Weather watch';n.details='Be careful';n.effectiveFrom='';n.effectiveUntil='';n.arrangement=undefined;n.levels=['College'];return {errors:validateEditor(n),scope:scopeForNotice(n)}})()`);
    assert.equal(r.errors.campuses, undefined);
    assert.equal(r.errors.effective, undefined);
    assert.equal(r.scope.kind, 'lgu');
    assert.equal(r.scope.jurisdictionId, '0730600000');
});

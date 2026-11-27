const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const source = fs.readFileSync(path.join(__dirname, '../dist/app.js'), 'utf8');
function setup({ role = 'school', legacy = null } = {}) {
    const local = new Map();
    const sessions = new Map();
    if (legacy)
        local.set('rtg_admin_preview_v1_0_20261125', JSON.stringify(legacy));
    const ctx = { Date, Intl, URL, console, Math, Number, Array, Object, Set, Map, String, JSON, Blob,
        crypto: require('node:crypto').webcrypto, location: { hash: '#/signin' }, document: { getElementById() { return {}; }, querySelector() { return null; } },
        setTimeout, clearTimeout, addEventListener() { }, scrollTo() { },
        localStorage: { getItem: k => local.has(k) ? local.get(k) : null, setItem: (k, v) => local.set(k, v), removeItem: k => local.delete(k) },
        sessionStorage: { getItem: k => sessions.get(k) || null, setItem: (k, v) => sessions.set(k, v), removeItem: k => sessions.delete(k) },
        React: { createElement: () => null, Fragment: () => null }, ReactDOM: { render: () => null }, globalThis: null,
        __RTG_DEV_MODE__: true };
    ctx.window = ctx;
    ctx.globalThis = ctx;
    vm.createContext(ctx);
    vm.runInContext(source, ctx);
    const run = code => vm.runInContext(code, ctx);
    if (role === 'school')
        run(`activateDevelopmentSession('usc-preview')`);
    if (role === 'lgu')
        run(`activateDevelopmentSession('cebu-city-lgu')`);
    if (role === 'system')
        run(`activateDevelopmentSession('system')`);
    return { run, local, sessions, ctx };
}
function obj(v) { return JSON.parse(JSON.stringify(v)); }
test('role navigation: School has Campuses, LGU does not, System has only platform pages', () => {
    for (const [role, expected] of [
        ['school', ['overview', 'new-announcement', 'announcements', 'campuses', 'co-admins', 'audit-log']],
        ['lgu', ['overview', 'new-announcement', 'announcements', 'co-admins', 'audit-log']],
        ['system', ['organizations', 'create-account', 'account-access']]
    ]) {
        const { run } = setup({ role });
        assert.deepEqual(obj(run('permittedRoutes()')), expected);
    }
});
test('LGU editor selects city by authoritative ID and rejects missing levels but not campuses', () => {
    const { run } = setup({ role: 'lgu' });
    const result = run(`(()=>{const n=blankEditor();n.title='Notice';n.details='Details';n.levels=['College'];const valid=validateEditor(n);n.levels=[];const empty=validateEditor(n);return {jurisdiction:n.jurisdictionId,campuses:valid.campuses,missingLevel:empty.levels,scope:scopeForNotice(n)}})()`);
    assert.equal(result.jurisdiction, '0730600000');
    assert.equal(result.campuses, undefined);
    assert.match(result.missingLevel, /education level/);
    assert.equal(result.scope.kind, 'lgu');
    assert.equal(result.scope.jurisdictionId, '0730600000');
});
test('authoritative policy: LGU suspension takes priority over school and school resumption', () => {
    const { run } = setup({ role: 'school' });
    const value = run(`(()=>{const school=db.announcements.filter(x=>x.type==='Class suspension');const lgu=loadWorkspaceStore('cebu-city-lgu').announcements;const c=db.campuses.find(x=>x.id==='usc-talamban');return resolvePolicyStatus(c,'College','Face-to-face',phtAt(0,12),school,lgu)})()`);
    assert.equal(value, 'suspended-by-lgu');
    const warning = run(`(()=>{const n=blankEditor();n.type='Resumption';n.modelVersion=3;n.title='Resume';n.details='Classes resume';n.campusIds=['usc-talamban'];n.levels=['College'];n.effectiveFrom=phtAt(0,8);n.effectiveUntil=phtAt(0,23);return {error:policyDecisionFor(n).message,governors:policyDecisionFor(n).evidence.length}})()`);
    assert.ok(warning.governors > 0);
    assert.match(warning.error, /already suspended|selected period/);
});
test('LGU scope excludes outside jurisdiction, other levels, modes and expired windows', () => {
    const { run } = setup({ role: 'school' });
    const results = run(`(()=>{const n=loadWorkspaceStore('cebu-city-lgu').announcements[0];const c=db.campuses[0];const outside={...c,id:'outside',jurisdictionId:'0731300000'};return [matchingSuspension(n,'lgu',outside,'College','Face-to-face',phtAt(0,12)),matchingSuspension(n,'lgu',c,'Elementary','Face-to-face',phtAt(0,12)),matchingSuspension(n,'lgu',c,'College','Online',phtAt(0,12)),matchingSuspension(n,'lgu',c,'College','Face-to-face',phtAt(2,12)),matchingSuspension(n,'lgu',c,'College','Face-to-face',phtAt(0,12))]})()`);
    assert.deepEqual(obj(results), [false, false, true, false, true]);
});
test('Cancelling own school notice does not cancel separate governing LGU notice', () => {
    const { run } = setup({ role: 'school' });
    const value = run(`(()=>{const local=cancelAnnouncement('notice_suspension');const lgu=loadWorkspaceStore('cebu-city-lgu').announcements;return {local,governing:lgu[0].lifecycle,scope:resolvePolicyStatus(db.campuses[0],'College','Face-to-face',phtAt(0,12),db.announcements,lgu)}})()`);
    assert.equal(value.local, true);
    assert.equal(value.governing, 'published');
    assert.equal(value.scope, 'suspended-by-lgu');
});
test('Cancellation of governing LGU notice recomputes rather than asserting ongoing', () => {
    const { run } = setup({ role: 'lgu' });
    const r = run(`(()=>{const done=cancelAnnouncement('lgu-cebu-suspension');const school=loadWorkspaceStore('usc-preview');const result=resolvePolicyStatus(school.campuses[0],'College','Face-to-face',phtAt(0,12),school.announcements,db.announcements);return {done,result}})()`);
    assert.equal(r.done, true);
    assert.equal(r.result, 'suspended-by-school');
});
test('Old v1.1 school data migrates without losing id or retracted/revision history', () => {
    const { run } = setup({ role: 'school' });
    const res = run(`(()=>{const st=initialStore();const old=st.announcements[0];old.lifecycle='retracted';old.version=4;old.revisions.push({version:4,at:new Date().toISOString(),actor:'Historic',summary:'Retracted',details:'Older history'});const migrated=migratedNotice(old,'usc-preview','school');return {id:migrated.id,life:migrated.lifecycle,version:migrated.version,revision:migrated.revisions.at(-1).summary,scope:migrated.scope.kind}})()`);
    assert.equal(res.id, 'notice_emergency');
    assert.equal(res.life, 'retracted');
    assert.equal(res.version, 4);
    assert.equal(res.revision, 'Retracted');
    assert.equal(res.scope, 'school');
});
test('Create LGU organization with city and account; no cross-jurisdiction duplicate or public role switch', () => {
    const { run } = setup({ role: 'system' });
    const result = run(`(()=>{initOrgForm();ui.orgName='Mandaue Government';ui.orgShortName='Mandaue City LGU';ui.orgOwner='City Administrator';ui.orgEmail='admin@mandaue.test';ui.orgType='lgu';ui.orgJurisdiction='0731300000';const valid=validateOrganization();commitOrganization();const created=platform.organizations.find(o=>o.name==='Mandaue Government');return {valid,orgId:created.id,status:created.status,kind:created.type,city:created.jurisdictionId,access:platform.access.find(x=>x.orgId===created.id).role,duplicate:(()=>{initOrgForm();ui.orgName='Other LGU';ui.orgShortName='Other LGU';ui.orgOwner='Other';ui.orgEmail='other@mandaue.test';ui.orgType='lgu';ui.orgJurisdiction='0731300000';return validateOrganization()})()}})()`);
    assert.equal(result.valid, '');
    assert.equal(result.status, 'pending');
    assert.equal(result.kind, 'lgu');
    assert.equal(result.city, '0731300000');
    assert.equal(result.access, 'lgu_admin');
    assert.match(result.duplicate, /already covers/);
});
test('Suspended organization or revoked access cannot reopen fixture account', () => {
    const { run } = setup({ role: 'system' });
    const status = run(`(()=>{changeOrgStatus('usc-preview','suspended');activateDevelopmentSession('usc-preview');return {session:session.role,status:platform.organizations.find(o=>o.id==='usc-preview').status,error:ui.loginError}})()`);
    assert.equal(status.session, 'system_admin');
    assert.equal(status.status, 'suspended');
    assert.match(status.error, /cannot access/);
});
test('School cannot navigate to System routes or see LGU-only data', () => {
    const { run } = setup({ role: 'school' });
    const result = run(`(()=>{const before=route;go('organizations');return {before,after:route,org:db.organization.id,visible:db.announcements.every(n=>n.orgId===db.organization.id)}})()`);
    assert.equal(result.before, 'overview');
    assert.equal(result.after, 'overview');
    assert.equal(result.org, 'usc-preview');
    assert.equal(result.visible, true);
});
test('Leaving unsaved form clears modal and pending route, Keep editing retains form', () => {
    const { run } = setup({ role: 'school' });
    const res = run(`(()=>{startEditor();editField('title','My unsaved title');go('overview');const initial=ui.modal?.title;dismissModal();const kept={route,dirty:ui.editorDirty,title:ui.editor.title,modal:ui.modal};go('overview');ui.modal.action();return {initial,kept,final:{route,dirty:ui.editorDirty,modal:ui.modal,pending:ui.pendingRoute}}})()`);
    assert.equal(res.initial, 'Leave this announcement?');
    assert.equal(res.kept.route, 'new-announcement');
    assert.equal(res.kept.dirty, true);
    assert.equal(res.kept.title, 'My unsaved title');
    assert.equal(res.kept.modal, null);
    assert.equal(res.final.route, 'overview');
    assert.equal(res.final.modal, null);
    assert.equal(res.final.pending, '');
});

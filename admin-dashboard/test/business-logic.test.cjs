const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const src = fs.readFileSync(path.join(__dirname, '../dist/app.js'), 'utf8');
function setup() {
    const store = new Map();
    const session = new Map([['rtg_admin_dev_session_v1_2', JSON.stringify({ uid: 'access-usc', orgId: 'usc-preview', displayName: 'Maria Santos', email: 'msantos@usc.edu.ph', role: 'organization_owner', devOnly: true })]]);
    const ctx = { Date, Intl, URL, console, Math, Number, Array, Object, Set, Map, String, JSON, Blob, crypto: require('node:crypto').webcrypto, location: { hash: '#/overview' }, document: { getElementById() { return {}; }, querySelector() { return null; } }, setTimeout, clearTimeout, addEventListener() { }, scrollTo() { }, localStorage: { getItem: k => store.get(k) || null, setItem: (k, v) => store.set(k, v), removeItem: k => store.delete(k) }, sessionStorage: { getItem: k => session.get(k) || null, setItem: (k, v) => session.set(k, v), removeItem: k => session.delete(k) }, React: { createElement: () => null, Fragment: () => null }, ReactDOM: { render: () => null }, globalThis: null };
    ctx.window = ctx;
    ctx.globalThis = ctx;
    ctx.__RTG_DEV_MODE__ = true;
    vm.createContext(ctx);
    vm.runInContext(src, ctx);
    return { ctx, store, run: (code) => vm.runInContext(code, ctx) };
}
test('seeded sample is organization-scoped and has stable campus counts', () => {
    const { run } = setup();
    assert.equal(run('db.organization.id'), 'usc-preview');
    assert.equal(run('db.campuses.reduce((sum,c)=>sum+c.followers,0)'), 12480);
    assert.equal(run('db.announcements.every(n=>n.orgId===db.organization.id)'), true);
});
test('required announcement scope and title are validated', () => {
    const { run } = setup();
    const errors = run('validateEditor(blankEditor())');
    assert.ok(errors.title);
    assert.ok(errors.details);
    assert.ok(errors.campuses);
    assert.ok(errors.levels);
});
test('partial effective period rejects end before start but allows across-midnight', () => {
    const { run } = setup();
    const early = run('(()=>{const n=blankEditor();n.title="X";n.details="Y";n.campusIds=["usc-talamban"];n.levels=["College"];n.effectiveUntil=new Date(Date.parse(n.effectiveFrom)-60000).toISOString();return validateEditor(n).effective})()');
    assert.match(early, /after/);
    const late = run('(()=>{const n=blankEditor();n.title="X";n.details="Y";n.campusIds=["usc-talamban"];n.levels=["College"];n.type="Partial class suspension";n.arrangement=undefined;n.window="Custom";n.effectiveUntil=n.classEffectiveUntil=new Date(Date.parse(n.effectiveFrom)+1000*60*60*30).toISOString();return validateEditor(n).effective})()');
    assert.equal(late, undefined);
});
test('preview recipient estimate uses selected campuses and levels', () => {
    const { run } = setup();
    assert.equal(run('(()=>{const n=blankEditor();n.arrangement="full_suspension";n.campusIds=["usc-talamban"];n.levels=["College"];return recipients(n)})()'), 4060);
});
test('overlap detector finds matching scope/time but excludes unrelated campus', () => {
    const { run } = setup();
    assert.equal(run('(()=>{const n=blankEditor();n.arrangement="full_suspension";n.campusIds=["usc-talamban"];n.levels=["College"];return overlaps(n).length})()'), 1);
    assert.equal(run('(()=>{const n=blankEditor();n.campusIds=["usc-south"];n.levels=["Senior High"];return overlaps(n).length})()'), 0);
});
test('saving a draft does not demote or alter a published announcement', () => {
    const { run } = setup();
    const result = run(`(()=>{const a=db.announcements.find(n=>n.id==='notice_suspension');const old=JSON.stringify(a);ui.editor=cloneNotice(a);ui.editingId=a.id;ui.editor.title='Updated draft';changeWholeDay(localPHT(a.effectiveFrom).slice(0,10));saveDraft();return {sourceSame:JSON.stringify(db.announcements.find(n=>n.id===a.id))===old,drafts:db.announcements.filter(n=>n.title==='Updated draft'&&n.lifecycle==='draft').length}})()`);
    assert.equal(result.sourceSame, true);
    assert.equal(result.drafts, 0);
});
test('confirming a local notice creates an auditable sample record', () => {
    const { run } = setup();
    const out = run(`(()=>{const initial=db.announcements.length,events=db.events.length;ui.editor=blankEditor();ui.editor.type='Weather advisory';ui.editor.title='Test notice';ui.editor.details='Details';ui.editor.campusIds=['usc-talamban'];ui.editor.levels=['College'];previewReview();confirmReview();return {count:db.announcements.length-initial,audit:db.events.length-events,mode:db.announcements.find(n=>n.title==='Test notice').lifecycle}})()`);
    assert.equal(out.count, 1);
    assert.equal(out.audit, 1);
    assert.equal(out.mode, 'published');
});
test('campus editing leaves historic announcement scope intact', () => {
    const { run } = setup();
    const out = run(`(()=>{const old=db.announcements.find(n=>n.id==='notice_emergency').campusIds.join(',');addCampus('Extra','0730600000',['College']);return {same:db.announcements.find(n=>n.id==='notice_emergency').campusIds.join(',')===old,has:db.campuses.some(c=>c.name==='Extra')}})()`);
    assert.equal(out.same, true);
    assert.equal(out.has, true);
});
test('invalid and duplicate invitation email must not create a new record', () => {
    const { run } = setup();
    const out = run(`(()=>{const c=db.members.length;ui.inviteEmail='invalid';saveInvite();const bad=db.members.length===c;ui.inviteEmail='jdelacruz@usc.edu.ph';saveInvite();return {bad,dupe:db.members.length===c,error:!!ui.inviteError}})()`);
    assert.equal(out.bad, true);
    assert.equal(out.dupe, true);
    assert.equal(out.error, true);
});

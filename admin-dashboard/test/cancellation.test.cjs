const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const source = fs.readFileSync(path.join(__dirname, '../dist/app.js'), 'utf8');
function setup() {
    const local = new Map();
    const session = new Map([['rtg_admin_dev_session_v1_2', JSON.stringify({ uid: 'access-usc', orgId: 'usc-preview', displayName: 'Maria Santos', email: 'msantos@usc.edu.ph', role: 'organization_owner', devOnly: true })]]);
    const ctx = { Date, Intl, URL, console, Math, Number, Array, Object, Set, Map, String, JSON, Blob,
        crypto: require('node:crypto').webcrypto, location: { hash: '#/overview' },
        document: { getElementById() { return {}; }, querySelector() { return null; } },
        setTimeout, clearTimeout, addEventListener() { }, scrollTo() { },
        localStorage: { getItem: k => local.get(k) || null, setItem: (k, v) => local.set(k, v), removeItem: k => local.delete(k) },
        sessionStorage: { getItem: k => session.get(k) || null, setItem: (k, v) => session.set(k, v) },
        React: { createElement: () => null, Fragment: () => null }, ReactDOM: { render: () => null }, globalThis: null };
    ctx.window = ctx;
    ctx.globalThis = ctx;
    ctx.__RTG_DEV_MODE__ = true;
    vm.createContext(ctx);
    vm.runInContext(source, ctx);
    return { ctx, local, run: (code) => vm.runInContext(code, ctx) };
}
test('active emergency cancellation changes lifecycle, metrics, events and persists', () => {
    const { run, local } = setup();
    const r = run(`(()=>{const before=db.announcements.filter(activeNotices).length;const notice=db.announcements.find(n=>n.id==='notice_emergency');const beforeEvents=db.events.length;requestCancel(notice);const modal=ui.modal;const cancelled=cancelAnnouncement(notice.id);const current=db.announcements.find(n=>n.id===notice.id);return {before,after:db.announcements.filter(activeNotices).length,modalTitle:modal.title,actionLabel:modal.actionLabel,safeLabel:modal.safeLabel,cancelled,life:current.lifecycle,version:current.version,revision:current.revisions.at(-1).summary,events:db.events.length-beforeEvents,event:db.events[0].action,status:noticeStatus(current)}})()`);
    assert.equal(r.before, 2);
    assert.equal(r.after, 1);
    assert.equal(r.life, 'cancelled');
    assert.equal(r.status, 'Cancelled');
    assert.equal(r.events, 1);
    assert.equal(r.event, 'Cancelled');
    assert.equal(r.version, 2);
    assert.equal(r.revision, 'Cancelled');
    assert.equal(r.cancelled, true);
    assert.equal(r.modalTitle, 'Cancel announcement?');
    assert.equal(r.actionLabel, 'Cancel announcement');
    assert.equal(r.safeLabel, 'Keep announcement');
    const persisted = JSON.parse(local.get('rtg_admin_preview_v1_0_20261125'));
    assert.equal(persisted.announcements.find(n => n.id === 'notice_emergency').lifecycle, 'cancelled');
});
test('cancelling the only emergency removes it from active emergency set', () => {
    const { run } = setup();
    const result = run(`(()=>{cancelAnnouncement('notice_emergency');const a=db.announcements.filter(activeNotices);return [a.filter(n=>n.type==='Emergency').length,a.length]})()`);
    assert.deepEqual(Array.from(result), [0, 1]);
});
test('cancel is idempotent, no second audit or revision', () => {
    const { run } = setup();
    const result = run(`(()=>{cancelAnnouncement('notice_emergency');const e=db.events.length,v=db.announcements.find(n=>n.id==='notice_emergency').version;const result=cancelAnnouncement('notice_emergency');return {result,events:db.events.length-e,versions:db.announcements.find(n=>n.id==='notice_emergency').version-v}})()`);
    assert.deepEqual(JSON.parse(JSON.stringify(result)), { result: false, events: 0, versions: 0 });
});
test('future-effective and scheduled announcements may be cancelled', () => {
    const { run } = setup();
    const r = run(`(()=>{const future=cancelAnnouncement('notice_future');const scheduled=cancelAnnouncement('notice_schedule');return {future,scheduled,f:noticeStatus(db.announcements.find(n=>n.id==='notice_future')),s:noticeStatus(db.announcements.find(n=>n.id==='notice_schedule'))}})()`);
    assert.equal(r.future, true);
    assert.equal(r.scheduled, true);
    assert.equal(r.f, 'Cancelled');
    assert.equal(r.s, 'Cancelled');
});
test('cancelled notices no longer produce overlap warnings', () => {
    const { run } = setup();
    const result = run(`(()=>{const n=blankEditor();n.arrangement='full_suspension';n.campusIds=['usc-talamban'];n.levels=['College'];const before=overlaps(n).length;cancelAnnouncement('notice_suspension');return {before,after:overlaps(n).length}})()`);
    assert.equal(result.before, 1);
    assert.equal(result.after, 0);
});
test('legacy withdrawn and resolved lifecycles are grouped but provenance retained', () => {
    const { run } = setup();
    const r = run(`(()=>{const a=db.announcements.find(n=>n.id==='notice_emergency');const b=db.announcements.find(n=>n.id==='notice_suspension');a.lifecycle='resolved';b.lifecycle='retracted';return {a:noticeStatus(a),ad:detailStatus(a),b:noticeStatus(b),bd:detailStatus(b),all:filteredNotices('All',true).length,past:filteredNotices('Past',true).some(x=>x.id===a.id),cancelled:filteredNotices('Cancelled',true).some(x=>x.id===b.id),originalA:a.lifecycle,originalB:b.lifecycle}})()`);
    assert.equal(r.a, 'Past');
    assert.equal(r.ad, 'Past');
    assert.equal(r.b, 'Cancelled');
    assert.equal(r.bd, 'Cancelled');
    assert.equal(r.all, 6);
    assert.equal(r.past, true);
    assert.equal(r.cancelled, true);
    assert.equal(r.originalA, 'resolved');
    assert.equal(r.originalB, 'retracted');
});
test('hidden malformed legacy source link cannot block editor validation', () => {
    const { run } = setup();
    const r = run(`(()=>{const n=blankEditor();n.title='Hello';n.details='Valid text';n.campusIds=['usc-talamban'];n.levels=['College'];n.sourceUrl='not-a-url';return {sourceError:validateEditor(n).sourceUrl,validUrl:safePostUrl('https://example.com/'),unsafeUrl:safePostUrl('javascript:alert(1)')}})()`);
    assert.equal(r.sourceError, undefined);
    assert.equal(r.validUrl, 'https://example.com/');
    assert.equal(r.unsafeUrl, '');
});
test('failed local storage write rolls back cancellation', () => {
    const { run } = setup();
    const r = run(`(()=>{const n=db.announcements.find(n=>n.id==='notice_emergency');const eventCount=db.events.length;localStorage.setItem=()=>{throw Error('disk unavailable')};const done=cancelAnnouncement(n.id);return {done,life:db.announcements.find(x=>x.id===n.id).lifecycle,events:db.events.length-eventCount}})()`);
    assert.equal(r.done, false);
    assert.equal(r.life, 'published');
    assert.equal(r.events, 0);
});
test('unknown tab values safely fall back; full list keeps historical records', () => {
    const { run } = setup();
    const r = run(`(()=>{const a=filteredNotices('Retracted',true).length,b=filteredNotices('All',true).length,c=filteredNotices('Invalid',false).map(n=>noticeStatus(n));return {a,b,validOverview:c.every(x=>x==='Active')}})()`);
    assert.equal(r.a, 6);
    assert.equal(r.b, 6);
    assert.equal(r.validOverview, true);
});

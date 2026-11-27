const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const code = fs.readFileSync(path.join(__dirname, '../dist/app.js'), 'utf8');
const source = require('../scripts/read-source.cjs').readSource(path.resolve(__dirname, '..'));
const css = fs.readFileSync(path.join(__dirname, '../styles.css'), 'utf8');
function setup(role = 'school') {
    const local = new Map(), session = new Map();
    const context = { Date, Intl, URL, console, Math, Number, Array, Object, Set, Map, String, JSON, Blob, crypto: require('node:crypto').webcrypto,
        location: { hash: '#/signin' }, document: { getElementById: () => ({}), querySelector: () => null, documentElement: { classList: { toggle() { } } }, addEventListener() { } }, scrollTo() { }, addEventListener() { }, setTimeout, clearTimeout,
        localStorage: { getItem: k => local.get(k) || null, setItem: (k, v) => local.set(k, v), removeItem: k => local.delete(k) },
        sessionStorage: { getItem: k => session.get(k) || null, setItem: (k, v) => session.set(k, v), removeItem: k => session.delete(k) },
        React: { createElement: () => null, Fragment: () => null }, ReactDOM: { render: () => null }, __RTG_DEV_MODE__: true };
    context.window = context;
    context.globalThis = context;
    vm.createContext(context);
    vm.runInContext(code, context);
    const run = x => vm.runInContext(x, context);
    run(`activateDevelopmentSession('${role === 'school' ? 'usc-preview' : role === 'lgu' ? 'cebu-city-lgu' : 'system'}')`);
    return { run, local, session };
}
const j = x => JSON.parse(JSON.stringify(x));
test('Type-specific Reason taxonomy excludes Holiday and irrelevant weather choices', () => {
    const { run } = setup();
    assert.deepEqual(j(run("reasonOptionsForType('Weather advisory')")), ['Heavy rain', 'Flooding', 'Typhoon signal', 'Other']);
    assert.deepEqual(j(run("reasonOptionsForType('Emergency')")), ['Heavy rain', 'Flooding', 'Typhoon signal', 'Power interruption', 'Transport strike', 'Other']);
    assert.deepEqual(j(run("reasonOptionsForType('Class suspension')")), ['Heavy rain', 'Flooding', 'Typhoon signal', 'Power interruption', 'Transport strike', 'Other']);
    assert.deepEqual(j(run("reasonOptionsForType('Resumption')")), []);
});
test('New notice cannot submit Holiday or stale cross-type reason', () => {
    for (const type of ['Weather advisory', 'Emergency', 'Class suspension']) {
        const { run } = setup();
        const result = run(`(()=>{const n=blankEditor();n.type=${JSON.stringify(type)};n.title='Test';n.details='Notice';n.campusIds=['usc-talamban'];n.levels=['College'];n.reason='Holiday';return validateEditor(n).reason})()`);
        assert.match(result, /valid reason/);
    }
    const { run } = setup();
    assert.match(run(`(()=>{const n=blankEditor();n.type='Weather advisory';n.reason='Power interruption';return validateEditor(n).reason})()`), /valid reason/);
});
test('Changing type corrects invalid reason and preserves meaningful input', () => {
    const { run } = setup();
    const r = run(`(()=>{ui.editor=blankEditor();ui.editor.title='Heavy weather';ui.editor.details='Stay safe';ui.editor.reason='Power interruption';changeNoticeType('Weather advisory');const a={reason:ui.editor.reason,title:ui.editor.title,details:ui.editor.details};changeNoticeType('Emergency');return {a,reason:ui.editor.reason}})()`);
    assert.deepEqual(j(r.a), { reason: 'Heavy rain', title: 'Heavy weather', details: 'Stay safe' });
    assert.equal(r.reason, 'Heavy rain');
});
test('Other requires custom text and drops stale text after selection changes', () => {
    const { run } = setup();
    const r = run(`(()=>{ui.editor=blankEditor();ui.editor.type='Weather advisory';ui.editor.reason='Other';ui.editor.otherReason='';const error=validateEditor(ui.editor).reason;editField('otherReason','Storm surge');const good=validateEditor(ui.editor).reason;editField('reason','Heavy rain');return {error,good,otherReason:ui.editor.otherReason,reason:ui.editor.reason}})()`);
    assert.match(r.error, /Enter a reason/);
    assert.equal(r.good, undefined);
    assert.equal(r.otherReason, '');
    assert.equal(r.reason, 'Heavy rain');
});
test('Legacy Holiday reason can remain in its own existing record but not on a new notice or different type', () => {
    const { run } = setup();
    const r = run(`(()=>{const old=db.announcements.find(x=>x.id==='notice_suspension');old.reason='Holiday';startEditor(old);const legacy={visible:visibleReasons(ui.editor).includes('Holiday'),valid:validateEditor(ui.editor).reason};changeNoticeType('Weather advisory');return {legacy,newReason:ui.editor.reason,newVisible:visibleReasons(ui.editor).includes('Holiday')}})()`);
    assert.equal(r.legacy.visible, true);
    assert.equal(r.legacy.valid, undefined);
    assert.equal(r.newVisible, false);
    assert.equal(r.newReason, 'Heavy rain');
});
test('LGU and School use same taxonomy with role-specific scope preserved', () => {
    const { run } = setup('lgu');
    const r = run(`(()=>{changeNoticeType('Weather advisory');return {reasons:reasonOptionsForType(ui.editor.type),scope:scopeForNotice(ui.editor).kind,city:ui.editor.jurisdictionId}})()`);
    assert.deepEqual(j(r.reasons), ['Heavy rain', 'Flooding', 'Typhoon signal', 'Other']);
    assert.equal(r.scope, 'lgu');
    assert.equal(r.city, '0730600000');
});
test('Overview Scheduled includes future-effective published records without changing their lifecycle', () => {
    const { run } = setup();
    const r = run(`(()=>{const n=db.announcements.find(x=>x.id==='notice_future');return {rows:filteredNotices('Scheduled').map(x=>x.id),old:noticeStatus(n),lifecycle:n.lifecycle,invalid:filteredNotices('Past').map(x=>x.id)}})()`);
    assert.ok(r.rows.includes('notice_future'));
    assert.equal(r.old, 'Scheduled');
    assert.equal(r.lifecycle, 'published');
    assert.ok(!r.invalid.includes('notice_future'));
});
test('Six full-list tabs are intact and legacy audit/version data survive', () => {
    const { run } = setup();
    const r = run(`(()=>{const n=db.announcements[0];return {all:filteredNotices('All',true).length,version:n.version,revisions:n.revisions.length,events:db.events.length,history:!!n.revisions}})()`);
    assert.ok(r.all > 0);
    assert.ok(r.revisions > 0);
    assert.ok(r.events > 0);
    assert.equal(r.history, true);
    assert.doesNotMatch(source, /\[\s*'Active'\s*,\s*'Upcoming'\s*,\s*'Scheduled'\s*,\s*'Past'\s*\]/);
    assert.match(source, /\[\s*'All'\s*,\s*'Active'\s*,\s*'Scheduled'\s*,\s*'Draft'\s*,\s*'Past'\s*,\s*'Cancelled'\s*\]/);
    assert.doesNotMatch(source, /<dt>Version<\/dt>/);
    assert.doesNotMatch(source, /<h3[^>]*>Revision history<\/h3>/);
});
test('Short name placeholder is absent, while edit restores real saved short name', () => {
    const { run } = setup('system');
    const r = run(`(()=>{initOrgForm();const newName=ui.orgShortName;const existing=platform.organizations.find(x=>x.id==='usc-preview');initOrgForm(existing);return {newName,edited:ui.orgShortName}})()`);
    assert.equal(r.newName, '');
    assert.equal(r.edited, 'USC Official');
    assert.doesNotMatch(source, /placeholder="USC Official"/);
});
test('Sign-in uses precise Soft Cloud paths with matching motion and reduced-motion override', () => {
    assert.match(source, /className="signin-cloud-illustration"/);
    assert.match(source, /M34 108 C14 105 11 86 21 72/);
    assert.match(css, /signin-cloud-float 3600ms/);
    assert.match(css, /signin-cloud-blink 5700ms/);
    assert.match(css, /@media\(prefers-reduced-motion:reduce\)/);
    assert.match(css, /\.rtg-tab-hidden \.signin-cloud-illustration/);
    assert.match(source, /An authorized authentication service is not configured/);
});
test('Draft and confirmation paths reject manipulated invalid reason values', () => {
    const { run } = setup();
    const r = run(`(()=>{ui.editor=blankEditor();ui.editor.title='A weather notice';ui.editor.type='Weather advisory';ui.editor.reason='Holiday';ui.editor.levels=['College'];ui.editor.campusIds=['usc-talamban'];const before=db.announcements.length;saveDraft();const draft={count:db.announcements.length,error:ui.validation.reason};ui.modal={type:'review',title:'Review announcement'};confirmReview();return {before,draft,after:db.announcements.length,modal:ui.modal}})()`);
    assert.equal(r.draft.count, r.before);
    assert.match(r.draft.error, /valid reason/);
    assert.equal(r.after, r.before);
    assert.equal(r.modal, null);
});

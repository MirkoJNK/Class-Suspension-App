const { test } = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm'), fs = require('node:fs'), path = require('node:path');
const code = fs.readFileSync(path.join(__dirname, '../dist/app.js'), 'utf8');
const root = path.join(__dirname, '..');
const j = x => JSON.parse(JSON.stringify(x));
function setup(role = 'school') {
    const local = new Map(), ss = new Map();
    const ctx = { Date, Intl, URL, console, Math, Number, Array, Object, Set, Map, String, JSON, Blob, crypto: require('node:crypto').webcrypto,
        location: { hash: '#/signin' }, document: { getElementById: () => ({}), querySelector: () => null, documentElement: { classList: { toggle() { } } }, addEventListener() { } }, scrollTo() { }, addEventListener() { }, setTimeout, clearTimeout,
        localStorage: { getItem: k => local.get(k) || null, setItem: (k, v) => local.set(k, v), removeItem: k => local.delete(k) },
        sessionStorage: { getItem: k => ss.get(k) || null, setItem: (k, v) => ss.set(k, v), removeItem: k => ss.delete(k) },
        React: { createElement: () => null, Fragment: () => null }, ReactDOM: { render: () => null }, __RTG_DEV_MODE__: true };
    ctx.window = ctx;
    ctx.globalThis = ctx;
    vm.createContext(ctx);
    vm.runInContext(code, ctx);
    const run = s => vm.runInContext(s, ctx);
    run(`activateDevelopmentSession('${role === 'school' ? 'usc-preview' : role === 'public' ? 'ctu-cebu-fixture' : role === 'lgu' ? 'cebu-city-lgu' : 'system'}')`);
    return { run, local, ss };
}
const schoolFixture = `const school=platform.organizations.find(o=>o.id===db.organization.id);
 const c=db.campuses.find(x=>x.active);
 const start=phtAt(1,6),end=phtAt(1,18);
 const candidate=blankEditor();candidate.orgId=school.id;candidate.campusIds=[c.id];candidate.levels=['College'];candidate.arrangement='full_suspension';candidate.type='Class suspension';candidate.effectiveFrom=start;candidate.effectiveUntil=end;candidate.classEffectiveFrom=start;candidate.classEffectiveUntil=end;
 const gov=loadWorkspaceStore('cebu-city-lgu').announcements[0];gov.lifecycle='published';gov.type='Class suspension';gov.arrangement='full_suspension';gov.effectiveFrom=start;gov.effectiveUntil=end;gov.classEffectiveFrom=start;gov.classEffectiveUntil=end;gov.levels=['College'];gov.schoolSectors=['public','private'];gov.scope.schoolSectors=['public','private'];gov.jurisdictionId='0730600000';
 const ctx={candidate,issuer:school,campuses:db.campuses,ownNotices:[],lguNotices:[gov],organizations:platform.organizations};`;
function result(role, changes, expression = 'evaluateConflict(ctx)') {
    const { run } = setup(role);
    return j(run(`(()=>{${schoolFixture}\n${changes || ''}\nreturn ${expression};})()`));
}
const spec = (desc, role, changes, outcome) => test(desc, () => assert.equal(result(role, changes).outcome, outcome));
// PSA source is cross-checked against official Cebu province + HUC tables.
test('Cebu canonical directory has 53 unique official entries and all three HUC IDs', () => {
    const { run } = setup();
    const data = j(run(`({size:JURISDICTIONS.length,unique:new Set(JURISDICTIONS.map(g=>g.id)).size,municipalities:JURISDICTIONS.filter(g=>g.kind==='municipality').length,cities:JURISDICTIONS.filter(g=>g.kind==='city').length,cebu:canonicalGeo('Cebu City'),mandaue:canonicalGeo('Mandaue City'),lapu:canonicalGeo('Lapu Lapu'),naga:canonicalGeo('Naga City')})`));
    assert.deepEqual(data, { size: 53, unique: 53, municipalities: 44, cities: 9, cebu: '0730600000', mandaue: '0731300000', lapu: '0731100000', naga: '0702234000' });
    const json = require('../data/cebu_psgc_2026_09.json');
    assert.equal(json.locations.length, 53);
});
test('Legacy PSGC alias migration is exact and missing city is not defaulted', () => { const { run } = setup(); assert.equal(run("canonicalGeo('ph-cebu-city')"), '0730600000'); assert.equal(run("canonicalGeo('ph-mandaue-city')"), '0731300000'); assert.equal(run("canonicalGeo('ph-naga-cebu')"), '0702234000'); assert.equal(run("canonicalGeo('Unverified City')"), undefined); });
test('Case, spacing and hyphen insensitive search supports Cebu and Lapu-Lapu', () => { const { run } = setup(); assert.equal(run("searchGeo('LAPU LAPU')[0].id"), '0731100000'); assert.equal(run("searchGeo(' man-daue ').some(x=>x.id==='0731300000')"), true); assert.equal(run("searchGeo('consolacion')[0].id"), '0702219000'); });
spec('Public-only city full suspension does not block private USC', 'school', "gov.schoolSectors=['public'];gov.scope.schoolSectors=['public'];", 'ALLOW');
spec('Private USC is covered by public and private LGU full suspension', 'school', '', 'BLOCK_FULLY_COVERED');
spec('Public CTU is covered by public-only LGU full suspension', 'public', "gov.schoolSectors=['public'];gov.scope.schoolSectors=['public'];", 'BLOCK_FULLY_COVERED');
spec('Public CTU is unaffected by private-only LGU suspension', 'public', "gov.schoolSectors=['private'];gov.scope.schoolSectors=['private'];", 'ALLOW');
spec('LGU jurisdiction mismatch does not affect Cebu campuses', 'school', "gov.jurisdictionId='0731300000';gov.scope.jurisdictionId='0731300000';", 'ALLOW');
spec('College-only LGU suspension does not block Graduate', 'school', "candidate.levels=['Graduate'];", 'ALLOW');
spec('A different day does not conflict', 'school', "candidate.effectiveFrom=phtAt(3,6);candidate.effectiveUntil=phtAt(3,18);", 'ALLOW');
spec('An unpublished scheduled LGU suspension is not exposed to school review', 'school', "gov.lifecycle='scheduled';", 'ALLOW');
spec('Cancelled LGU notice no longer governs', 'school', "gov.lifecycle='cancelled';", 'ALLOW');
spec('Resumption is blocked by published matching LGU full suspension', 'school', "candidate.type='Resumption';candidate.modelVersion=3;candidate.arrangement='face_to_face';", 'BLOCK_FULLY_COVERED');
spec('Online asynchronous is not silently equated with a full suspension', 'school', "candidate.arrangement='online_asynchronous';", 'UNRESOLVED_POLICY');
spec('Online synchronous is not silently equated with full suspension', 'school', "gov.arrangement='online_synchronous';", 'UNRESOLVED_POLICY');
spec('Legacy unknown LGU sector is unresolved instead of assumed public+private', 'school', "gov.schoolSectors=undefined;gov.scope.schoolSectors=undefined;", 'UNRESOLVED_POLICY');
spec('Legacy ambiguous full suspension arrangement is not guessed', 'school', "gov.arrangement=undefined;", 'UNRESOLVED_POLICY');
spec('Unknown school classification does not silently allow LGU conflicts', 'school', "school.schoolSector=undefined;", 'UNRESOLVED_POLICY');
spec('Missing campus PSGC code produces unresolved, not allow', 'school', "c.jurisdictionId=undefined;c.city='Unknown municipality';", 'UNRESOLVED_POLICY');
spec('School cannot publish to a campus owned by another organization', 'school', "candidate.campusIds=['ctu-cebu-main'];", 'ACCESS_DENIED');
test('LGU cannot change its assigned city via candidate scope', () => { const { run } = setup('lgu'); const out = run("(()=>{const n=blankEditor();n.jurisdictionId='0731300000';return evaluateConflict({candidate:n,issuer:platform.organizations.find(o=>o.id==='cebu-city-lgu'),campuses:[],ownNotices:[],lguNotices:[],organizations:platform.organizations}).outcome})()"); assert.equal(out, 'ACCESS_DENIED'); });
test('Full coverage gives contextual evidence with exact issuer, pair and time', () => {
    const r = result('school', '');
    assert.equal(r.outcome, 'BLOCK_FULLY_COVERED');
    assert.equal(r.evidence[0].issuerName, 'Cebu City Government');
    assert.match(r.evidence[0].pairs[0], /usc-talamban\|College/);
    assert.ok(r.evidence[0].end > r.evidence[0].start);
});
test('College/Gaduate partial overlap offers explicit level correction without changing draft', () => {
    const r = result('school', "candidate.levels=['College','Graduate'];");
    assert.equal(r.outcome, 'PARTIAL_CONFLICT');
    assert.deepEqual(r.correction.levels, ['Graduate']);
    assert.equal(r.partialTime, false);
});
test('Non-overlapping time touching the effective end does not conflict', () => {
    const r = result('school', "candidate.effectiveFrom=end;candidate.effectiveUntil=phtAt(1,22);");
    assert.equal(r.outcome, 'ALLOW');
});
test('Partial time overlap must be edited manually, not autocorrected', () => {
    const r = result('school', "candidate.effectiveFrom=phtAt(1,12);candidate.effectiveUntil=phtAt(1,22);");
    assert.equal(r.outcome, 'PARTIAL_CONFLICT');
    assert.equal(r.partialTime, true);
    assert.equal(r.correction, undefined);
});
test('School same campus and level full suspension is duplicate regardless of title', () => {
    const r = result('school', "ctx.lguNotices=[];const own={...gov,id:'school-full',orgId:school.id,campusIds:[c.id],scope:{kind:'school',organizationId:school.id,campusIds:[c.id],levelIds:['College'],deliveryMode:'All'},title:'Different title',arrangement:'full_suspension'};ctx.ownNotices=[own];");
    assert.equal(r.outcome, 'BLOCK_FULLY_COVERED');
    assert.equal(r.evidence[0].reason, 'OWN_DUPLICATE');
});
test('Identical scheduled-to-publish own full suspension blocks a second scheduled notice', () => {
    const r = result('school', "ctx.lguNotices=[];ctx.ownNotices=[{...gov,id:'school-future',orgId:school.id,campusIds:[c.id],lifecycle:'scheduled',arrangement:'full_suspension'}];");
    assert.equal(r.outcome, 'BLOCK_FULLY_COVERED');
});
test('Editing existing notice ignores its own record ID in conflict check', () => {
    const r = result('school', "ctx.lguNotices=[];candidate.id='same';ctx.ownNotices=[{...gov,id:'same',orgId:school.id,campusIds:[c.id],arrangement:'full_suspension'}];");
    assert.equal(r.outcome, 'ALLOW');
});
test('Cancelled own suspension stops blocking future notice', () => {
    const r = result('school', "ctx.lguNotices=[];ctx.ownNotices=[{...gov,id:'old',orgId:school.id,campusIds:[c.id],lifecycle:'cancelled',arrangement:'full_suspension'}];");
    assert.equal(r.outcome, 'ALLOW');
});
test('Same campus, arrangement, overlapping hours but changed instruction is unresolved', () => {
    const r = result('school', "ctx.lguNotices=[];ctx.ownNotices=[{...gov,id:'old',orgId:school.id,campusIds:[c.id],arrangement:'online_asynchronous'}];");
    assert.equal(r.outcome, 'UNRESOLVED_POLICY');
});
test('School mixed campuses returns partial conflict and specific campus removal', () => {
    const r = result('school', "ctx.lguNotices=[];candidate.campusIds=['usc-talamban','usc-downtown'];const own={...gov,id:'old',orgId:school.id,campusIds:['usc-talamban'],arrangement:'full_suspension'};ctx.ownNotices=[own];");
    assert.equal(r.outcome, 'PARTIAL_CONFLICT');
    assert.deepEqual(r.correction.campusIds, ['usc-downtown']);
});
test('LGU school type sets and education levels are independent dimensions', () => {
    const { run } = setup('lgu');
    const r = j(run(`(()=>{const n=blankEditor();n.title='Test';n.details='Test';n.levels=['College'];n.schoolSectors=['public'];const good=validateEditor(n);n.schoolSectors=[];const invalid=validateEditor(n);return {good:good.schoolSectors,invalid:invalid.schoolSectors,scope:scopeForNotice(n)}})()`));
    assert.equal(r.good, undefined);
    assert.match(r.invalid, /Public or Private/);
    assert.equal(r.scope.kind, 'lgu');
});
test('Super Admin School sector is required, persisted, and not required for LGU', () => {
    const { run } = setup('system');
    const r = j(run(`(()=>{initOrgForm();ui.orgName='New public college';ui.orgShortName='Public College';ui.orgOwner='Admin';ui.orgEmail='admin@public.example';const bad=validateOrganization();ui.orgSector='public';const good=validateOrganization();commitOrganization();const org=platform.organizations.find(o=>o.name==='New public college');initOrgForm();ui.orgType='lgu';ui.orgName='New LGU';ui.orgShortName='LGU';ui.orgOwner='Admin';ui.orgEmail='admin@lgu.example';ui.orgJurisdiction='0731300000';const lgu=validateOrganization();return {bad,good,sector:org.schoolSector,lgu}})()`));
    assert.match(r.bad, /Public or Private/);
    assert.equal(r.good, '');
    assert.equal(r.sector, 'public');
    assert.equal(r.lgu, '');
});
test('Active and published future-effective LGU notices are visible only to matching school sector', () => {
    const { run } = setup('school');
    let r = j(run(`(()=>{const st=loadWorkspaceStore('cebu-city-lgu');const n=st.announcements[0];n.schoolSectors=['private'];n.scope.schoolSectors=['private'];n.arrangement='full_suspension';n.effectiveFrom=phtAt(1,0);n.effectiveUntil=phtAt(2,0);localStorage.setItem(ORG_KEY_PREFIX+'cebu-city-lgu',JSON.stringify(st));return applicableLGUNotices().map(x=>({future:x.startsLater,id:x.notice.id}))})()`));
    assert.ok(r.some(x => x.future));
    const absent = j(run(`(()=>{const st=loadWorkspaceStore('cebu-city-lgu');st.announcements[0].schoolSectors=['public'];st.announcements[0].scope.schoolSectors=['public'];localStorage.setItem(ORG_KEY_PREFIX+'cebu-city-lgu',JSON.stringify(st));return applicableLGUNotices().length})()`));
    assert.equal(absent, 0);
});
test('Unpublished LGU scheduled notice never appears on school Overview', () => {
    const { run } = setup('public');
    const len = run(`(()=>{const st=loadWorkspaceStore('cebu-city-lgu');st.announcements[0].schoolSectors=['public'];st.announcements[0].lifecycle='scheduled';localStorage.setItem(ORG_KEY_PREFIX+'cebu-city-lgu',JSON.stringify(st));return applicableLGUNotices().length})()`);
    assert.equal(len, 0);
});
test('Default status recomputation applies waiting before 6 AM and ongoing at cutoff', () => {
    const { run } = setup();
    const a = run(`statusAfterCancellation(phtAt(1,5,59),[],db.campuses[0],'College','private',[])`);
    const b = run(`statusAfterCancellation(phtAt(1,6),[],db.campuses[0],'College','private',[])`);
    assert.equal(a, 'Waiting for announcement');
    assert.match(b, /Classes ongoing/);
});
test('Cancellation fallback still suspended when another governing LGU notice remains', () => {
    const { run } = setup();
    const r = run(`(()=>{const n=loadWorkspaceStore('cebu-city-lgu').announcements[0];n.arrangement='full_suspension';n.schoolSectors=['private'];return statusAfterCancellation(phtAt(0,12),[],db.campuses[0],'College','private',[n])})()`);
    assert.equal(r, 'Suspended');
});
test('Informational notices never act as class status suspensions', () => {
    const r = result('school', "candidate.type='Emergency';", 'evaluateConflict(ctx).outcome');
    assert.equal(r, 'ALLOW');
});
test('Two-stage review catches a newly published conflict before confirmation', () => {
    const { run } = setup('school');
    const r = j(run(`(()=>{const start=phtAt(2,0),end=phtAt(3,0);ui.editor=blankEditor();ui.editor.type='Class suspension';ui.editor.title='New College suspension';ui.editor.details='Official text';ui.editor.campusIds=['usc-talamban'];ui.editor.levels=['College'];ui.editor.arrangement='full_suspension';ui.editor.effectiveFrom=ui.editor.classEffectiveFrom=start;ui.editor.effectiveUntil=ui.editor.classEffectiveUntil=end;const before=db.announcements.length;previewReview();const initialModal=ui.modal.type;const st=loadWorkspaceStore('cebu-city-lgu');const n=st.announcements[0];n.arrangement='full_suspension';n.schoolSectors=['private'];n.scope.schoolSectors=['private'];n.levels=['College'];n.effectiveFrom=start;n.effectiveUntil=end;n.lifecycle='published';n.version++;localStorage.setItem(ORG_KEY_PREFIX+'cebu-city-lgu',JSON.stringify(st));confirmReview();return {initialModal,after:ui.modal.type,count:db.announcements.length-before,reason:ui.policyDecision.outcome}})()`));
    assert.equal(r.initialModal, 'review');
    assert.equal(r.after, 'policy');
    assert.equal(r.count, 0);
    assert.equal(r.reason, 'BLOCK_FULLY_COVERED');
});
test('Explicit partial correction changes draft only after confirmation', () => {
    const { run } = setup('school');
    const result = j(run(`(()=>{ui.editor=blankEditor();ui.editor.levels=['College','Graduate'];ui.editor.campusIds=['usc-talamban'];ui.editor.arrangement='full_suspension';ui.editor.effectiveFrom=phtAt(2,0);ui.editor.effectiveUntil=phtAt(3,0);const n=loadWorkspaceStore('cebu-city-lgu').announcements[0];n.arrangement='full_suspension';n.schoolSectors=['private'];n.scope.schoolSectors=['private'];n.levels=['College'];n.effectiveFrom=ui.editor.effectiveFrom;n.effectiveUntil=ui.editor.effectiveUntil;localStorage.setItem(ORG_KEY_PREFIX+'cebu-city-lgu',JSON.stringify({...loadWorkspaceStore('cebu-city-lgu'),announcements:[n]}));ui.policyDecision=policyDecisionFor(ui.editor);const before=ui.editor.levels.slice();proposePolicyCorrection();const offered=ui.policyProposed?.levels;applyPolicyCorrection();return {before,offered,after:ui.editor.levels,dirty:ui.editorDirty}})()`));
    assert.deepEqual(result.before, ['College', 'Graduate']);
    assert.deepEqual(result.offered, ['Graduate']);
    assert.deepEqual(result.after, ['Graduate']);
    assert.equal(result.dirty, true);
});

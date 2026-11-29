function matchingSuspension(n: Notice, issuer: 'school' | 'lgu', campus: Campus, level: string, mode: string, instant: string): boolean {
    if (!isSuspension(n) || n.lifecycle !== 'published' || (n.arrangement != null && !cancellationInstruction(n)) || !Number.isFinite(Date.parse(statusInterval(n).from)) || !Number.isFinite(Date.parse(statusInterval(n).to)) || Date.parse(statusInterval(n).from) > Date.parse(instant) || Date.parse(statusInterval(n).to) <= Date.parse(instant))
        return false;
    if (!n.levels.includes(level) || (!n.arrangement && !isPartial(n) && !(n.mode === 'All' || mode === 'All' || n.mode === mode)))
        return false;
    if (issuer === 'lgu')
        return !!campus.jurisdictionId && (n.scope?.kind === 'lgu' ? n.scope.jurisdictionId : n.jurisdictionId) === campus.jurisdictionId;
    return n.campusIds.includes(campus.id);
}
function resolvePolicyStatus(campus: Campus, level: string, mode: string, instant: string, school: Notice[], lgu: Notice[]): 'suspended-by-lgu' | 'suspended-by-school' | 'undetermined' {
    // Proposed v1.2 policy ONLY. The official SRS still specifies school precedence.
    if (lgu.some(n => matchingSuspension(n, 'lgu', campus, level, mode, instant)))
        return 'suspended-by-lgu';
    if (school.some(n => matchingSuspension(n, 'school', campus, level, mode, instant) && !resumptionSupersedes(n, school, e => e.campusIds.includes(campus.id) && e.levels.includes(level), Date.parse(instant))))
        return 'suspended-by-school';
    return 'undetermined'; // Never manufacture an 'ongoing' status.
}
function governingLGUSuspensions(n: Notice): Notice[] {
    if (db.organization.type !== 'school')
        return [];
    const campus = db.campuses.filter(c => n.campusIds.includes(c.id));
    const lguOrgs = platform.organizations.filter(o => o.type === 'lgu' && o.status === 'verified');
    return lguOrgs.flatMap(org => loadWorkspaceStore(org.id).announcements).filter(g => g.lifecycle === 'published' && isSuspension(g) && n.levels.some(level => campus.some(c => matchingSuspension(g, 'lgu', c, level, n.arrangement ? 'All' : n.mode, new Date(Math.max(Date.parse(statusInterval(g).from), Date.parse(statusInterval(n).from))).toISOString()))) && Date.parse(statusInterval(g).to) > Date.parse(statusInterval(n).from) && Date.parse(statusInterval(g).from) < Date.parse(statusInterval(n).to));
}
function policyInputFor(n: Notice): PolicyInput {
    const issuer = platform.organizations.find(x => x.id === db.organization.id)!;
    const freshLocal = FIREBASE_ADMIN_ENABLED ? db.announcements : loadWorkspaceStore(db.organization.id).announcements;
    const lgus = platform.organizations.filter(o => o.type === 'lgu' && o.status === 'verified' && o.id !== db.organization.id)
        .flatMap(o => loadWorkspaceStore(o.id).announcements);
    return {
        candidate: { ...n, orgId: db.organization.id, scope: scopeForNotice(n) },
        issuer,
        campuses: db.campuses,
        ownNotices: freshLocal,
        lguNotices: lgus,
        organizations: platform.organizations
    };
}
function policyDecisionFor(n: Notice) { return evaluateConflict(policyInputFor(n)); }
function reviewDatasetFingerprint(n: Notice) {
    const context = policyInputFor(n);
    return policyFingerprint([
        context.candidate,
        ...context.ownNotices,
        ...context.lguNotices.filter(n => n.lifecycle === 'published')
    ]);
}
function readablePairs(pairs: string[]) {
    return pairs.slice(0, 4).map(pair => {
        const [id, level] = pair.split('|');
        return (db.campuses.find(c => c.id === id)?.name || (id === 'public' ? 'Public' : id === 'private' ? 'Private' : id)) + ' / ' + level;
    }).join(', ') + (pairs.length > 4 ? ' and more' : '');
}
type ApplicableLGUNotice = {
    source: 'applicable_lgu';
    notice: Notice;
    issuer: Organization;
    scope: string;
    matchedPairs: {
        campusId: string;
        campusName: string;
        level: string;
    }[];
    startsLater: boolean;
    allowedActions: readonly [
        'view'
    ];
};
// Single applicability selector for overview and external read-only details.
// Does not mutate the school's announcement store or infer authority from titles.
function selectSchoolVisibleLGU(school: Organization, campuses: Campus[], sources: {
    issuer: Organization;
    notice: Notice;
}[], at = Date.now()): ApplicableLGUNotice[] {
    if (school.type !== 'school' || !orgActiveVerified(school) || !school.schoolSector)
        return [];
    const result: ApplicableLGUNotice[] = [];
    for (const { issuer, notice: n } of sources) {
        if (issuer.type !== 'lgu' || !orgActiveVerified(issuer) || n.orgId !== issuer.id || n.lifecycle !== 'published' || !isSuspension(n))
            continue;
        const from = Date.parse(statusInterval(n).from), to = Date.parse(statusInterval(n).to);
        if (!Number.isFinite(from) || !Number.isFinite(to) || from >= to || to <= at)
            continue;
        const nJurisdiction = canonicalGeo(n.scope?.kind === 'lgu' ? n.scope.jurisdictionId : n.jurisdictionId);
        if (!nJurisdiction || nJurisdiction !== canonicalGeo(issuer.jurisdictionId))
            continue;
        const sectors = n.schoolSectors || (n.scope?.kind === 'lgu' ? n.scope.schoolSectors : undefined);
        if (!sectors?.includes(school.schoolSector))
            continue;
        const matches = campuses.filter(c => c.active && canonicalGeo(c.jurisdictionId || c.city) === nJurisdiction)
            .flatMap(c => c.levels.filter(level => n.levels.includes(level)).map(level => ({ campusId: c.id, campusName: c.name, level })));
        if (!matches.length)
            continue;
        // Display the ORIGINAL LGU education-level scope in canonical order. Never flatten
        // matched campus-level pairs into the table subtitle (they remain in matchedPairs).
        const scope = [...new Set(n.levels)].sort((a, b) => LEVELS.indexOf(a) - LEVELS.indexOf(b)).join(', ');
        result.push({
            source: 'applicable_lgu',
            notice: n,
            issuer,
            scope,
            matchedPairs: matches,
            startsLater: from > at,
            allowedActions: ['view']
        });
    }
    return result.sort((a, b) => Date.parse(statusInterval(a.notice).from) - Date.parse(statusInterval(b.notice).from) || a.notice.orgId.localeCompare(b.notice.orgId) || a.notice.id.localeCompare(b.notice.id));
}
function applicableLGUNotices(at = Date.now()): ApplicableLGUNotice[] {
    if (db.organization.type !== 'school')
        return [];
    const school = platform.organizations.find(o => o.id === db.organization.id);
    if (!school)
        return [];
    const sources = platform.organizations.filter(o => o.type === 'lgu' && orgActiveVerified(o))
        .flatMap(issuer => loadWorkspaceStore(issuer.id).announcements.map(notice => ({ issuer, notice })));
    return selectSchoolVisibleLGU(school, db.campuses, sources, at);
}
function openExternalLGU(n: Notice) {
    const match = applicableLGUNotices().find(x => x.notice.id === n.id && x.notice.orgId === n.orgId);
    if (!match)
        return;
    ui.externalNotice = match.notice;
    ui.externalScope = scopeText(match.notice);
    ui.modal = { type: 'lgu-detail', title: 'LGU announcement' };
    update();
}
function scopeForNotice(n: Notice): AnnouncementScope {
    return db.organization.type === 'lgu' ? {
        kind: 'lgu',
        organizationId: db.organization.id,
        jurisdictionId: db.organization.jurisdictionId || '',
        levelIds: [...n.levels],
        deliveryMode: n.mode,
        schoolSectors: n.schoolSectors
    } : {
        kind: 'school',
        organizationId: db.organization.id,
        campusIds: [...n.campusIds],
        levelIds: [...n.levels],
        deliveryMode: n.mode
    };
}

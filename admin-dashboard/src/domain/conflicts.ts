// v1.5 independently testable policy. Local preview results must be rechecked by an
// authorized transactional backend before any real publication.
type PolicyOutcome = 'ALLOW' | 'BLOCK_FULLY_COVERED' | 'PARTIAL_CONFLICT' | 'UNRESOLVED_POLICY' | 'ACCESS_DENIED';
type PolicyEvidence = {
    noticeId: string;
    issuerId: string;
    issuerName: string;
    reason: 'LGU_GOVERNS' | 'OWN_DUPLICATE' | 'MODE_UNRESOLVED' | 'LEGACY_UNRESOLVED' | 'UNKNOWN_CLASSIFICATION';
    pairs: string[];
    start: string;
    end: string;
    title: string;
};
type PolicyDecision = {
    outcome: PolicyOutcome;
    evidence: PolicyEvidence[];
    coveredPairs: string[];
    uncoveredPairs: string[];
    partialTime: boolean;
    correction?: {
        campusIds: string[];
        levels: string[];
        schoolSectors?: SchoolSector[];
    };
    message: string;
};
type PolicyInput = {
    candidate: Notice;
    issuer: Organization;
    campuses: Campus[];
    ownNotices: Notice[];
    lguNotices: Notice[];
    organizations: Organization[];
};
function pairForCampus(c: Campus, level: string) { return c.id + '|' + level; }
function sameIntervalOverlap(a: string, b: string, c: string, d: string) {
    const a0 = Date.parse(a), a1 = Date.parse(b), b0 = Date.parse(c), b1 = Date.parse(d);
    return [a0, a1, b0, b1].every(Number.isFinite) && a0 < b1 && b0 < a1;
}
function matchingPairs(n: Notice, issuer: Organization, campuses: Campus[]): string[] {
    if (n.scope?.kind === 'lgu' || issuer.type === 'lgu') {
        const sectors = n.schoolSectors || (n.scope?.kind === 'lgu' ? n.scope.schoolSectors : undefined) || [];
        return sectors.flatMap(sector => n.levels.map(level => sector + '|' + level));
    }
    return campuses.filter(c => n.campusIds.includes(c.id) && c.active).flatMap(c => n.levels.filter(l => c.levels.includes(l)).map(l => pairForCampus(c, l)));
}
function intervalCoverage(segments: [
    number,
    number
][], from: number, to: number): boolean {
    const sorted = segments.filter(([a, b]) => b > a).sort((a, b) => a[0] - b[0]);
    let reach = from;
    for (const [a, b] of sorted) {
        if (a > reach)
            return false;
        reach = Math.max(reach, b);
        if (reach >= to)
            return true;
    }
    return false;
}
function evaluateConflict(input: PolicyInput): PolicyDecision {
    const { candidate: n, issuer, campuses, ownNotices, lguNotices } = input;
    const empty = (outcome: PolicyOutcome, message: string, evidence: PolicyEvidence[] = [], coveredPairs: string[] = [], uncoveredPairs: string[] = [], partialTime = false, correction?: PolicyDecision['correction']): PolicyDecision => ({ outcome, message, evidence, coveredPairs, uncoveredPairs, partialTime, correction });
    if (n.orgId !== issuer.id || (n.scope?.organizationId && n.scope.organizationId !== issuer.id) ||
        (issuer.type === 'lgu' && (!canonicalGeo(n.jurisdictionId) || canonicalGeo(n.jurisdictionId) !== canonicalGeo(issuer.jurisdictionId))) ||
        (issuer.type === 'school' && n.campusIds.some(id => !campuses.some(c => c.id === id && c.active))))
        return empty('ACCESS_DENIED', 'The selected organization or campus is not authorized.');
    if (!isClassNotice(n))
        return empty('ALLOW', '');
    if (timelessResumption(n) && (statusInterval(n).from || statusInterval(n).to || n.window))
        return empty('UNRESOLVED_POLICY', 'Resumption takes effect on publication and cannot have an effective period.');
    const range = statusInterval(n), event = timelessResumption(n), start = event ? Date.parse(n.publishAt || new Date().toISOString()) : Date.parse(range.from), end = event ? start : Date.parse(range.to);
    if (!Number.isFinite(start) || !Number.isFinite(end) || (!event && end <= start))
        return empty('UNRESOLVED_POLICY', 'Check the effective dates and times.');
    if (issuer.type === 'school' && !issuer.schoolSector)
        return empty('UNRESOLVED_POLICY', 'School type must be confirmed before checking LGU coverage.');
    if (issuer.type === 'school' && n.campusIds.some(id => !canonicalGeo(campuses.find(c => c.id === id)?.jurisdictionId)))
        return empty('UNRESOLVED_POLICY', 'Confirm the campus city or municipality first.');
    if (issuer.type === 'lgu' && (!n.schoolSectors?.length || !n.schoolSectors.every(s => s === 'public' || s === 'private')))
        return empty('UNRESOLVED_POLICY', 'Select Public or Private school targeting.');
    const allPairs = matchingPairs(n, issuer, campuses);
    if (!allPairs.length)
        return empty('UNRESOLVED_POLICY', 'Select valid campus and education level combinations.');
    const evidence: PolicyEvidence[] = [], coverage = new Map<string, [
        number,
        number
    ][]>(), unresolved: string[] = [];
    const relevantOwn = ownNotices.filter(o => o.id !== n.id && isSuspension(o) && (o.lifecycle === 'published' || o.lifecycle === 'scheduled'));
    const relevantLGU = issuer.type === 'school' ? lguNotices.filter(o => isSuspension(o) && o.lifecycle === 'published') : [];
    for (const other of [...relevantOwn, ...relevantLGU]) {
        const isLgu = issuer.type === 'school' && other.orgId !== issuer.id;
        if (event ? !(Date.parse(statusInterval(other).from) <= start && start < Date.parse(statusInterval(other).to) && (other.lifecycle === 'published' || !!n.publishAt)) : !sameIntervalOverlap(range.from, range.to, statusInterval(other).from, statusInterval(other).to))
            continue;
        const otherIssuer = input.organizations.find(o => o.id === other.orgId);
        if (!otherIssuer)
            continue;
        const targetPairs: string[] = [];
        if (isLgu) {
            const juris = canonicalGeo(other.scope?.kind === 'lgu' ? other.scope.jurisdictionId : other.jurisdictionId);
            if (!juris)
                continue;
            const sectors = other.schoolSectors || (other.scope?.kind === 'lgu' ? other.scope.schoolSectors : undefined);
            for (const c of campuses.filter(c => n.campusIds.includes(c.id) && canonicalGeo(c.jurisdictionId) === juris)) {
                for (const l of n.levels.filter(l => c.levels.includes(l) && other.levels.includes(l))) {
                    if (!sectors?.length) {
                        unresolved.push('LGU school type needs confirmation');
                        continue;
                    }
                    if (sectors.includes(issuer.schoolSector!))
                        targetPairs.push(pairForCampus(c, l));
                }
            }
        }
        else {
            if (issuer.type === 'school') {
                for (const c of campuses.filter(c => n.campusIds.includes(c.id) && other.campusIds.includes(c.id)))
                    for (const l of n.levels.filter(l => other.levels.includes(l) && c.levels.includes(l)))
                        targetPairs.push(pairForCampus(c, l));
            }
            else if (canonicalGeo(other.jurisdictionId) === canonicalGeo(n.jurisdictionId)) {
                const sectors = other.schoolSectors || (other.scope?.kind === 'lgu' ? other.scope.schoolSectors : undefined);
                if (!sectors?.length) {
                    unresolved.push('Older LGU notice has unknown school type');
                    continue;
                }
                for (const sector of n.schoolSectors || [])
                    if (sectors.includes(sector))
                        for (const level of n.levels)
                            if (other.levels.includes(level))
                                targetPairs.push(sector + '|' + level);
            }
        }
        if (!event && !isLgu && other.lifecycle === 'published') {
            // A prior permitted face-to-face resumption releases only its own matching pairs.
            for (let i = targetPairs.length - 1; i >= 0; i--) {
                const [id, level] = targetPairs[i].split('|');
                if (resumptionSupersedes(other, ownNotices, e => e.levels.includes(level) && (issuer.type === 'school' ? e.campusIds.includes(id) : e.schoolSectors?.includes(id as SchoolSector) === true), Math.max(start, Date.now())))
                    targetPairs.splice(i, 1);
            }
        }
        if (!targetPairs.length)
            continue;
        const oldFull = cancellationInstruction(other);
        const newFull = cancellationInstruction(n);
        // A matching own cancellation may be resumed; online/unknown arrangements remain unresolved.
        if (event && !isLgu && oldFull && releasesCancellation(n) && issuer.type === 'school')
            continue;
        const blockType = isLgu ? (oldFull && (newFull || n.type === 'Resumption') ? 'LGU_GOVERNS' : 'MODE_UNRESOLVED') :
            oldFull && newFull ? 'OWN_DUPLICATE' : 'MODE_UNRESOLVED';
        const reason = (!other.arrangement && !isPartial(other) ? 'LEGACY_UNRESOLVED' : blockType) as PolicyEvidence['reason'];
        const ev: PolicyEvidence = {
            noticeId: other.id,
            issuerId: other.orgId,
            issuerName: otherIssuer.name,
            reason,
            pairs: [...new Set(targetPairs)],
            start: new Date(Math.max(start, Date.parse(statusInterval(other).from))).toISOString(),
            end: new Date(Math.min(end, Date.parse(statusInterval(other).to))).toISOString(),
            title: other.title
        };
        evidence.push(ev);
        if (reason === 'MODE_UNRESOLVED' || reason === 'LEGACY_UNRESOLVED') {
            unresolved.push('Class arrangement needs review');
            continue;
        }
        for (const pair of targetPairs) {
            const list = coverage.get(pair) || [];
            list.push([
                Math.max(start, Date.parse(statusInterval(other).from)),
                Math.min(end, Date.parse(statusInterval(other).to))
            ]);
            coverage.set(pair, list);
        }
    }
    const covered = (pair: string) => event ? !!coverage.get(pair)?.length : intervalCoverage(coverage.get(pair) || [], start, end);
    if (unresolved.length && !allPairs.every(covered))
        return empty('UNRESOLVED_POLICY', evidence.length ? evidence[0].issuerName + ' has already announced a different class arrangement for these students and times.' : "We can't confirm whether these class arrangements conflict. Review the existing announcement.", evidence);
    const fullyCovered = allPairs.filter(covered);
    const partiallyTimed = allPairs.some(pair => !!coverage.get(pair)?.length && !covered(pair));
    const touched = allPairs.filter(pair => (coverage.get(pair) || []).length > 0);
    const uncovered = allPairs.filter(pair => !touched.includes(pair));
    if (!touched.length)
        return empty('ALLOW', '');
    const fullTime = fullyCovered.length === allPairs.length;
    if (fullTime)
        return empty('BLOCK_FULLY_COVERED', evidence.length && evidence[0].reason === 'LGU_GOVERNS' ? 'These classes are already suspended by ' + evidence[0].issuerName + ' for the selected period.' : 'These classes are already suspended for the selected period.', evidence, fullyCovered, [], false);
    let correction: PolicyDecision['correction'];
    if (!partiallyTimed && issuer.type === 'school') {
        const campusesRemaining = n.campusIds.filter(id => !allPairs.filter(p => p.startsWith(id + '|')).every(p => touched.includes(p)));
        const levelsRemaining = n.levels.filter(level => !allPairs.filter(p => p.endsWith('|' + level)).every(p => touched.includes(p)));
        const candidates = [
            { campusIds: campusesRemaining, levels: n.levels },
            { campusIds: n.campusIds, levels: levelsRemaining }
        ];
        correction = candidates.find(c => c.campusIds.length && c.levels.length && allPairs.some(p => c.campusIds.includes(p.split('|')[0]) && c.levels.includes(p.split('|')[1])) && !touched.some(p => c.campusIds.includes(p.split('|')[0]) && c.levels.includes(p.split('|')[1])));
    }
    else if (!partiallyTimed && issuer.type === 'lgu') {
        const sectorRemaining = (n.schoolSectors || []).filter(sector => !allPairs.filter(p => p.startsWith(sector + '|')).every(p => touched.includes(p)));
        const levelRemaining = n.levels.filter(l => !allPairs.filter(p => p.endsWith('|' + l)).every(p => touched.includes(p)));
        const opts = [
            { schoolSectors: sectorRemaining, levels: n.levels },
            { schoolSectors: n.schoolSectors, levels: levelRemaining }
        ];
        const chosen = opts.find(c => c.schoolSectors?.length && c.levels.length && !touched.some(p => c.schoolSectors!.includes(p.split('|')[0] as SchoolSector) && c.levels.includes(p.split('|')[1])));
        if (chosen)
            correction = { campusIds: [], levels: chosen.levels, schoolSectors: chosen.schoolSectors };
    }
    return empty('PARTIAL_CONFLICT', partiallyTimed ? 'The selected period overlaps an existing suspension. Change the time range.' : 'Part of your selection is already suspended.', evidence, touched, uncovered, partiallyTimed, correction);
}
function policyFingerprint(notices: Notice[]): string {
    return JSON.stringify(notices.map(n => [
        n.orgId,
        n.id,
        n.version,
        n.lifecycle,
        n.type,
        n.arrangement,
        n.neutralResumption,
        n.publishAt,
        n.publishedAt,
        n.statusEventAt,
        n.classEffectiveFrom,
        n.classEffectiveUntil,
        n.effectiveFrom,
        n.effectiveUntil,
        n.levels,
        n.campusIds,
        n.schoolSectors
    ]).sort((a, b) => String(a[0]) + String(a[1]) < String(b[0]) + String(b[1]) ? -1 : 1));
}
function resumptionSupersedes(suspension: Notice, events: Notice[], matches: (n: Notice) => boolean, at: number): boolean {
    if (!cancellationInstruction(suspension))
        return false;
    return events.some(e => {
        if (!timelessResumption(e) || e.lifecycle !== 'published' || e.orgId !== suspension.orgId || !matches(e) || !releasesCancellation(e))
            return false;
        const time = Date.parse(e.statusEventAt || e.publishedAt), published = Date.parse(suspension.updatedAt || suspension.publishedAt || suspension.createdAt);
        return Number.isFinite(time) && Number.isFinite(published) && published < time && time <= at && Date.parse(statusInterval(suspension).from) <= time && time < Date.parse(statusInterval(suspension).to);
    });
}
function statusAfterCancellation(instant: string, remaining: Notice[], campus: Campus, level: string, sector: SchoolSector, lgus: Notice[]): string {
    const at = Date.parse(instant);
    const schoolMatch = (n: Notice) => n.campusIds.includes(campus.id) && n.levels.includes(level);
    const lguMatch = (n: Notice) => n.schoolSectors?.includes(sector) === true && n.levels.includes(level) && !!canonicalGeo(campus.jurisdictionId) && canonicalGeo(n.jurisdictionId) === canonicalGeo(campus.jurisdictionId);
    const active = (n: Notice) => n.lifecycle === 'published' && isSuspension(n) && cancellationInstruction(n) && at >= Date.parse(statusInterval(n).from) && at < Date.parse(statusInterval(n).to);
    const applicable = lgus.filter(n => active(n) && lguMatch(n));
    const governing = applicable.find(n => !isPartial(n)) || applicable[0]; // LGU resumption authority remains unspecified.
    if (governing)
        return isPartial(governing) ? 'Partially suspended' : 'Suspended';
    const own = remaining.filter(n => active(n) && schoolMatch(n) && !resumptionSupersedes(n, remaining, schoolMatch, at));
    if (own.some(n => !isPartial(n)))
        return 'Suspended';
    if (own.length)
        return 'Partially suspended';
    const time = localPHT(instant).slice(11, 16);
    return time < '06:00' ? 'Waiting for announcement' : 'Classes ongoing (no suspension announced)';
}

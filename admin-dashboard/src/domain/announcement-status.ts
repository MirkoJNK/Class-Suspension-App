const activeNotices = (n: Notice) => {
    if (FIREBASE_ADMIN_ENABLED)
        return noticeStatus(n) === 'Active';
    if (n.lifecycle !== 'published' || timelessResumption(n))
        return false;
    if (isInformational(n)) {
        // New informational notices are current after publication until explicitly cancelled.
        // Older notices with a recorded expiration retain their original visibility rule.
        return ((n.modelVersion === 3 || n.modelVersion === 4) && !n.legacyInfoWindow) || !n.effectiveUntil ? true : !!n.effectiveFrom && Date.parse(n.effectiveFrom) <= Date.now() && Date.parse(n.effectiveUntil) > Date.now();
    }
    const { from, to } = statusInterval(n);
    return !!from && !!to && Date.parse(from) <= Date.now() && Date.parse(to) > Date.now();
};
type DisplayStatus = 'Active' | 'Scheduled' | 'Draft' | 'Past' | 'Cancelled';
function noticeStatus(n: Notice, at = Date.now()): DisplayStatus {
    if (n.lifecycle === 'retracted' || n.lifecycle === 'cancelled')
        return 'Cancelled';
    if (n.lifecycle === 'resolved')
        return 'Past';
    if (n.lifecycle !== 'published')
        return n.lifecycle === 'scheduled' ? 'Scheduled' : 'Draft';
    if (timelessResumption(n))
        return 'Past'; // Published event, not an indefinitely active interval.
    if (isInformational(n)) {
        if ((!FIREBASE_ADMIN_ENABLED && (n.modelVersion === 3 || n.modelVersion === 4) && !n.legacyInfoWindow) || !n.effectiveUntil)
            return 'Active';
        return Date.parse(n.effectiveUntil) <= at ? 'Past' : Date.parse(n.effectiveFrom) > at ? 'Scheduled' : 'Active';
    }
    const { from, to } = statusInterval(n);
    if (!from || !to)
        return 'Past';
    if (Date.parse(to) <= at)
        return 'Past';
    if (Date.parse(from) > at)
        return 'Scheduled';
    return 'Active';
}
function detailStatus(n: Notice): DisplayStatus { return noticeStatus(n); }
function safePostUrl(value: string): string {
    try {
        const u = new URL(value);
        return ['https:', 'http:'].includes(u.protocol) ? u.href : '';
    }
    catch {
        return '';
    }
}
function scopeText(n: Notice) {
    if (n.scope?.kind === 'lgu' || (n.orgId === db.organization.id && db.organization.type === 'lgu')) {
        return locationLabel(n.scope?.kind === 'lgu' ? n.scope.jurisdictionId : n.jurisdictionId) + ' / ' + n.levels.join(', ');
    }
    return n.campusIds.map(id => db.campuses.find(c => c.id === id)?.name || 'Unknown campus').join(', ') + ' / ' + n.levels.join(', ');
}
function recipients(n: Notice) {
    if (n.scope?.kind === 'lgu' || db.organization.type === 'lgu')
        return 0;
    let total = 0;
    for (const id of n.campusIds) {
        const c = db.campuses.find(x => x.id === id);
        if (c)
            total += Math.round(c.followers * n.levels.filter(level => c.levels.includes(level)).length / Math.max(1, c.levels.length));
    }
    return total;
}
function overlaps(n: Notice) {
    if (!isSuspension(n) || (n.arrangement && !cancellationInstruction(n)))
        return [];
    const { from, to } = statusInterval(n);
    return db.announcements.filter(other => other.id !== n.id && other.lifecycle === 'published' && isSuspension(other) && (!other.arrangement || cancellationInstruction(other)) && (db.organization.type === 'lgu' ? (other.jurisdictionId === n.jurisdictionId) : other.campusIds.some(x => n.campusIds.includes(x))) && other.levels.some(x => n.levels.includes(x)) && (!other.arrangement && !n.arrangement ? other.mode === 'All' || n.mode === 'All' || other.mode === n.mode : true) && Date.parse(statusInterval(other).from) < Date.parse(to) && Date.parse(from) < Date.parse(statusInterval(other).to));
}

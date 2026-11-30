const noticeTypes = {
    'Class suspension': 'class_suspension', 'Partial class suspension': 'partial_suspension',
    Resumption: 'resumption', Emergency: 'emergency', 'Weather advisory': 'weather_advisory', 'General notice': 'general_notice'
};
const arrangements = new Set(['full_suspension', 'online_asynchronous', 'online_synchronous', 'face_to_face']);
const dateTime = value => typeof value === 'string' && Number.isFinite(Date.parse(value));
const listContains = (list, item) => Array.isArray(list) && list.includes(item);
const verified = org => org?.accountStatus === 'active' && org.verificationStatus === 'verified';

function matchesNoticeScope(scope, publisher, selection) {
    if (!listContains(scope?.levelIds, selection.levelId)) return false;
    const { org, id } = publisher;
    const { schoolId, campusId, school, campus } = selection;
    if (org.type === 'school') {
        return id === schoolId && scope.kind === 'school' && scope.organizationId === id &&
            listContains(scope.campusIds, campusId);
    }
    return org.type === 'lgu' && scope.kind === 'lgu' && Boolean(campus.jurisdictionId) &&
        org.jurisdictionId === campus.jurisdictionId && scope.jurisdictionId === campus.jurisdictionId &&
        ['public', 'private'].includes(school.schoolSector) && listContains(scope.schoolSectors, school.schoolSector);
}

function toStudentNotice(notice, publisher, selection, now) {
    const { campus } = selection;
    const { org, id } = publisher;
    const scope = notice?.scope;
    const type = Object.hasOwn(noticeTypes, notice?.type) ? noticeTypes[notice.type] : null;
    if (!type || notice.orgId !== id || !['published', 'cancelled', 'retracted', 'resolved'].includes(notice.lifecycle) ||
        !dateTime(notice.publishedAt) || Date.parse(notice.publishedAt) > now ||
        !matchesNoticeScope(scope, publisher, selection)) return null;
    const isSchool = org.type === 'school';
    if (![notice.id, notice.title, notice.details, org.name].every(value => typeof value === 'string' && value.trim())) return null;
    const from = notice.classEffectiveFrom || notice.effectiveFrom;
    const to = notice.classEffectiveUntil || notice.effectiveUntil;
    const cancelled = ['cancelled', 'retracted'].includes(notice.lifecycle);
    return {
        id: notice.id, title: notice.title, message: notice.details, issuer: org.name,
        official: true, issuerOrganizationId: id, issuerType: org.type,
        announcementType: type, arrangement: arrangements.has(notice.arrangement) ? notice.arrangement : null,
        lifecycle: cancelled ? 'retracted' : notice.lifecycle, retracted: cancelled,
        emergency: type === 'emergency' && notice.lifecycle === 'published',
        publishedAt: notice.publishedAt,
        ...(dateTime(notice.updatedAt) ? { updatedAt: notice.updatedAt } : {}),
        ...(notice.neutralResumption === true && dateTime(notice.statusEventAt) ?
            { neutralResumption: true, statusEventAt: notice.statusEventAt } : {}),
        ...(dateTime(from) && dateTime(to) && Date.parse(from) < Date.parse(to) ? { effectiveStart: from, effectiveEnd: to } : {}),
        ...(notice.sourceUrl ? { sourceUrl: notice.sourceUrl } : {}),
        ...(Number.isInteger(notice.version) ? { sourceVersion: String(notice.version) } : {}),
        ...(isSchool ? { schoolIds: [id], campusCoverage: 'targeted', campusIds: scope.campusIds } :
            { jurisdictionId: scope.jurisdictionId, schoolSectors: scope.schoolSectors }),
        levelIds: scope.levelIds, affectedScope: `${campus.name} · ${selection.levelLabel}`
    };
}

function createStudentApi({ db, RequestError, levelIds, isRecordId }) {
    const labels = new Map(Object.entries(levelIds).map(([label, id]) => [id, label]));

    async function read(url) {
        const schoolId = url.searchParams.get('schoolId');
        const campusId = url.searchParams.get('campusId');
        const levelId = url.searchParams.get('levelId');
        const levelLabel = labels.get(levelId);
        if (!isRecordId(schoolId) || !isRecordId(campusId) || !levelLabel) {
            throw new RequestError(400, 'Choose a school, campus, and education level.');
        }
        const schoolRef = db.collection('organizations').doc(schoolId);
        return db.runTransaction(async tx => {
            const [schoolDoc, campusDoc] = await tx.getAll(schoolRef, schoolRef.collection('campuses').doc(campusId));
            const school = schoolDoc.data();
            const campus = campusDoc.data();
            if (!verified(school) || school.type !== 'school' || campus?.active !== true || !listContains(campus.levels, levelLabel)) {
                throw new RequestError(404, 'This school, campus, and level are unavailable.');
            }
            const selection = { schoolId, campusId, levelId, levelLabel, school, campus };
            const publishers = [schoolDoc];
            if (campus.jurisdictionId && ['public', 'private'].includes(school.schoolSector)) {
                const local = await tx.get(db.collection('organizations').where('jurisdictionId', '==', campus.jurisdictionId));
                publishers.push(...local.docs.filter(doc => doc.get('type') === 'lgu' && verified(doc.data())));
            }
            const now = Date.now();
            const notices = await Promise.all(publishers.map(async publisher => {
                const snapshot = await tx.get(publisher.ref.collection('announcements').where('notice.lifecycle', 'in', ['published', 'cancelled', 'retracted', 'resolved']));
                return snapshot.docs.map(doc => toStudentNotice(doc.get('notice'), { id: publisher.id, org: publisher.data() }, selection, now)).filter(Boolean);
            }));
            return { selection, now, notices: notices.flat().sort((a, b) => Date.parse(b.publishedAt) - Date.parse(a.publishedAt)) };
        }, { readOnly: true });
    }

    async function respond(url) {
        const { selection, now, notices } = await read(url);
        if (url.pathname.endsWith('/announcements')) return { officialScopeResolved: true, items: notices };
        const status = currentStatus(selection, now, notices);
        const labels = { ongoing: 'Classes ongoing', waiting: 'Waiting for announcement',
            suspended: 'Classes suspended', partial: 'Partial class suspension' };
        return { ...status, statusLabel: labels[status.state], details: status.basis || status.affectedScope };
    }

    function currentStatus(selection, now, notices) {
        const checkedAt = new Date(now).toISOString();
        const base = { official: true, resolverApproved: true, checkedAt,
            schoolId: selection.schoolId, campusId: selection.campusId, levelId: selection.levelId };
        const candidates = notices.filter(notice => notice.lifecycle === 'published' &&
            ['class_suspension', 'partial_suspension', 'resumption'].includes(notice.announcementType));
        const releases = candidates.filter(notice => notice.neutralResumption && Date.parse(notice.statusEventAt) <= now);
        const within = candidates.filter(notice => Date.parse(notice.effectiveStart) <= now && now < Date.parse(notice.effectiveEnd));
        const releaseFor = notice => releases.find(release =>
            (notice.announcementType === 'partial_suspension' || notice.arrangement === 'full_suspension') &&
            release.issuerOrganizationId === notice.issuerOrganizationId &&
                Date.parse(release.statusEventAt) >= Date.parse(notice.effectiveStart) &&
                Date.parse(release.statusEventAt) < Date.parse(notice.effectiveEnd) &&
                Date.parse(release.statusEventAt) > Date.parse(notice.updatedAt || notice.publishedAt));
        const active = within.filter(notice => !releaseFor(notice));
        const school = active.filter(notice => notice.issuerType === 'school');
        const preferred = school.length ? school : active;
        if (preferred.length > 1 || preferred.some(notice => notice.announcementType === 'resumption' ||
            notice.announcementType === 'class_suspension' && notice.arrangement !== 'full_suspension')) {
            throw new RequestError(503, 'This status needs an approved conflict or resumption rule.');
        }
        const controlling = preferred[0];
        if (controlling) return {
            ...base, state: controlling.announcementType === 'partial_suspension' ? 'partial' : 'suspended',
            issuer: controlling.issuer, updatedAt: controlling.updatedAt || controlling.publishedAt,
            affectedScope: controlling.affectedScope, effectiveStart: controlling.effectiveStart, effectiveEnd: controlling.effectiveEnd,
            announcementId: controlling.id
        };
        const afterCutoff = new Date(now + 8 * 60 * 60 * 1000).getUTCHours() >= 6;
        const release = within.map(releaseFor).find(Boolean);
        if (release) return { ...base, state: 'ongoing', issuer: release.issuer, updatedAt: release.statusEventAt,
            affectedScope: release.affectedScope, announcementId: release.id, basis: 'Classes resumed for the selected campus and level.' };
        return { ...base, issuer: selection.school.name, updatedAt: checkedAt,
            state: afterCutoff ? 'ongoing' : 'waiting',
            basis: afterCutoff ? 'No matching suspension announced as of the 6:00 AM PHT cutoff.' : 'Awaiting an announcement before the 6:00 AM PHT cutoff.' };
    }

    return { respond };
}

module.exports = { createStudentApi, matchesNoticeScope, verified };

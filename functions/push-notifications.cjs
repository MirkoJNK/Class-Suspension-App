const { createHash } = require('node:crypto');

const categoryByType = {
    'General notice': 'suspensions',
    'Class suspension': 'suspensions',
    'Partial class suspension': 'suspensions',
    Resumption: 'suspensions',
    Emergency: 'emergencies',
    'Weather advisory': 'weather'
};
const preferences = ['suspensions', 'emergencies', 'weather', 'reminders'];
const platforms = ['android', 'ios', 'web'];
const key = value => createHash('sha256').update(value).digest('hex');

function createPushNotifications({ db, RequestError, levelIds, isRecordId }) {
    const registrations = db.collection('pushRegistrations');
    const events = db.collection('pushEvents');
    const levelLabels = new Map(Object.entries(levelIds).map(([label, id]) => [id, label]));

    async function changeRegistration(identity, input, remove) {
        if (!['password', 'google.com'].includes(identity.firebase?.sign_in_provider)) {
            throw new RequestError(403, 'A student account is required to register a device.');
        }
        const { token } = input;
        if (typeof token !== 'string' || !/^[\x21-\x7E]{16,4096}$/.test(token)) {
            throw new RequestError(400, 'A valid device registration token is required.');
        }
        const ref = registrations.doc(key(token));
        if (remove) {
            await db.runTransaction(async tx => {
                if ((await tx.get(ref)).get('uid') === identity.uid) tx.delete(ref);
            });
            return;
        }

        const { platform, follows, categories } = input;
        if (!platforms.includes(platform) || !Array.isArray(follows) || !follows.length ||
            !preferences.every(category => typeof categories?.[category] === 'boolean')) {
            throw new RequestError(400, 'Choose valid device settings and followed campuses.');
        }
        const unique = new Map();
        for (const follow of follows) {
            const { schoolId, campusId, levelId } = follow ?? {};
            if (!isRecordId(schoolId) || !isRecordId(campusId) || !levelLabels.has(levelId)) {
                throw new RequestError(400, 'Choose a valid school, campus, and education level.');
            }
            unique.set(`${schoolId}/${campusId}/${levelId}`, { schoolId, campusId, levelId });
        }

        await db.runTransaction(async tx => {
            const registration = await tx.get(ref);
            if (registration.exists && registration.get('uid') !== identity.uid) {
                throw new RequestError(409, 'This device registration is already in use.');
            }
            const followRecords = [...unique.values()];
            const refs = new Map();
            for (const { schoolId, campusId } of followRecords) {
                const school = db.collection('organizations').doc(schoolId);
                const campus = school.collection('campuses').doc(campusId);
                refs.set(school.path, school);
                refs.set(campus.path, campus);
            }
            const records = new Map((await tx.getAll(...refs.values())).map(doc => [doc.ref.path, doc.data()]));
            for (const { schoolId, campusId, levelId } of followRecords) {
                const path = `organizations/${schoolId}`;
                const school = records.get(path);
                const campus = records.get(`${path}/campuses/${campusId}`);
                if (school?.type !== 'school' || school.accountStatus !== 'active' ||
                    school.verificationStatus !== 'verified' || campus?.active !== true ||
                    !campus.levels?.includes(levelLabels.get(levelId))) {
                    throw new RequestError(404, 'This school, campus, and level are unavailable.');
                }
            }
            tx.set(ref, {
                uid: identity.uid, token, platform, follows: followRecords, updatedAt: Date.now(),
                categories: Object.fromEntries(preferences.map(category => [category, categories[category]]))
            });
        });
    }

    function enqueue(tx, { notice, previous, organizationName, action }) {
        const wasPublished = previous?.lifecycle === 'published';
        const published = notice.lifecycle === 'published';
        if (!published && !(wasPublished && ['cancelled', 'retracted', 'resolved'].includes(notice.lifecycle))) return;
        const category = categoryByType[notice.type] ?? null;
        const eventId = key(`${notice.orgId}/${notice.id}/${notice.version}`);
        const priorScopes = new Map();
        if (wasPublished) {
            for (const revision of previous.revisions ?? []) {
                const snapshot = revision.previousSnapshot;
                if (snapshot?.publishedAt && snapshot.scope) {
                    priorScopes.set(JSON.stringify(snapshot.scope), snapshot.scope);
                }
            }
        }
        tx.create(events.doc(eventId), {
            announcementId: notice.id, organizationId: notice.orgId, organizationName,
            title: notice.title, announcementType: notice.type, version: notice.version,
            lifecycle: notice.lifecycle, action, category, committedAt: notice.updatedAt,
            currentScope: published ? notice.scope : null,
            previousScope: wasPublished ? previous.scope ?? null : null,
            priorScopes: [...priorScopes.values()],
            effectiveFrom: notice.effectiveFrom || null, effectiveUntil: notice.effectiveUntil || null,
            state: 'pending', dispatchAt: Date.parse(notice.updatedAt)
        });
    }

    return { changeRegistration, enqueue };
}

module.exports = { createPushNotifications };

const { randomUUID } = require('node:crypto');
const { FieldPath, FieldValue } = require('firebase-admin/firestore');
const { matchesNoticeScope, verified } = require('./student-api.cjs');

const minute = 60_000;
const maxAttempts = 4;
const deliveryWindow = 24 * 60 * minute;
const pageSize = 50;
const remove = FieldValue.delete();
const manilaDate = new Intl.DateTimeFormat('en-PH', { dateStyle: 'medium', timeZone: 'Asia/Manila' });

function expiration(event) {
    const end = Date.parse(event.effectiveUntil);
    const retention = Date.parse(event.committedAt) + deliveryWindow;
    return event.lifecycle === 'published' && Number.isFinite(end) ? Math.min(retention, end) : retention;
}

function matchingFollow(registration, event, publisher, records, levelLabels) {
    if (registration?.platform !== 'android' || !registration.token ||
        event.category !== 'emergencies' && registration.categories?.[event.category] !== true) return null;

    let previous = null;
    for (const follow of registration.follows ?? []) {
        const path = 'organizations/' + follow.schoolId;
        const school = records.get(path);
        const campus = records.get(path + '/campuses/' + follow.campusId);
        const levelLabel = levelLabels.get(follow.levelId);
        if (!verified(school) || school.type !== 'school' || campus?.active !== true ||
            !levelLabel || !campus.levels?.includes(levelLabel)) continue;
        const selection = { ...follow, school, campus };
        const label = campus.name + ' · ' + levelLabel;
        if (matchesNoticeScope(event.currentScope, publisher, selection)) return { label, removed: false };
        if (matchesNoticeScope(event.previousScope, publisher, selection) ||
            (event.priorScopes ?? []).some(scope => matchesNoticeScope(scope, publisher, selection))) {
            previous ??= { label, removed: event.lifecycle === 'published' };
        }
    }
    return previous;
}

function createAndroidPushWorker({ db, startAt, send, levelIds, now = Date.now, random = Math.random }) {
    const organizations = db.collection('organizations');
    const events = db.collection('pushEvents');
    const registrations = db.collection('pushRegistrations');
    const deliveries = db.collection('pushDeliveries');
    const levelLabels = new Map(Object.entries(levelIds).map(([label, id]) => [id, label]));

    async function followedRecords(tx, devices) {
        const refs = new Map();
        for (const device of devices) {
            for (const { schoolId, campusId } of device.get('follows') ?? []) {
                const school = organizations.doc(schoolId);
                const campus = school.collection('campuses').doc(campusId);
                refs.set(school.path, school);
                refs.set(campus.path, campus);
            }
        }
        if (!refs.size) return new Map();
        return new Map((await tx.getAll(...refs.values())).map(document => [document.ref.path, document.data()]));
    }

    async function eventContext(tx, event) {
        const committed = Date.parse(event?.committedAt);
        if (!event?.category || !Number.isFinite(committed) || committed < startAt) return { state: 'skipped' };
        if (expiration(event) <= now()) return { state: 'expired' };
        const orgRef = organizations.doc(event.organizationId);
        const [orgDoc, noticeDoc] = await tx.getAll(orgRef, orgRef.collection('announcements').doc(event.announcementId));
        if (!verified(orgDoc.data())) return { state: 'skipped' };
        if (noticeDoc.get('notice.version') !== event.version) return { state: 'superseded' };
        return { publisher: { id: orgDoc.id, org: orgDoc.data() } };
    }

    async function fanOut(eventRef) {
        return db.runTransaction(async tx => {
            const event = (await tx.get(eventRef)).data();
            if (!Number.isFinite(event?.dispatchAt)) return;
            const { publisher, state } = await eventContext(tx, event);
            if (state) {
                tx.update(eventRef, { state, dispatchAt: remove });
                return;
            }
            let query = registrations.where('platform', '==', 'android').orderBy(FieldPath.documentId()).limit(pageSize);
            if (event.cursor) query = query.startAfter(event.cursor);
            const devices = await tx.get(query);
            const records = await followedRecords(tx, devices.docs);
            let queued = event.queuedDeviceCount ?? 0;
            for (const device of devices.docs) {
                if (!matchingFollow(device.data(), event, publisher, records, levelLabels)) continue;
                tx.create(deliveries.doc(eventRef.id + '_' + device.id), {
                    eventId: eventRef.id, registrationId: device.id, uid: device.get('uid'),
                    state: 'queued', attemptCount: 0, dueAt: now()
                });
                queued++;
            }
            const done = devices.size < pageSize;
            tx.update(eventRef, {
                state: done ? 'queued' : 'pending', queuedDeviceCount: queued,
                dispatchAt: done ? remove : event.dispatchAt,
                cursor: done ? remove : devices.docs.at(-1).id
            });
        });
    }

    async function claim(ref) {
        return db.runTransaction(async tx => {
            const delivery = (await tx.get(ref)).data();
            if (!Number.isFinite(delivery?.dueAt) || delivery.dueAt > now()) return null;
            if (delivery.state === 'sending') {
                // FCM may have accepted the request before the worker stopped.
                tx.update(ref, { state: 'submissionUnknown', lastError: 'worker-interrupted', dueAt: remove, claimId: remove });
                return null;
            }
            const [eventDoc, registration] = await tx.getAll(
                events.doc(delivery.eventId), registrations.doc(delivery.registrationId)
            );
            const event = eventDoc.data();
            const { publisher, state } = await eventContext(tx, event);
            const records = state || !registration.exists ? null : await followedRecords(tx, [registration]);
            const match = records && registration.get('uid') === delivery.uid &&
                matchingFollow(registration.data(), event, publisher, records, levelLabels);
            if (!match) {
                tx.update(ref, { state: state ?? 'skipped', dueAt: remove });
                return null;
            }
            const claimId = randomUUID();
            const attemptCount = delivery.attemptCount + 1;
            tx.update(ref, { claimId, attemptCount, state: 'sending', dueAt: now() + 2 * minute });
            return { claimId, attemptCount, event, match, registration };
        });
    }

    async function finish(ref, work, result) {
        await db.runTransaction(async tx => {
            const delivery = (await tx.get(ref)).data();
            if (delivery?.claimId !== work.claimId) return;
            const patch = { claimId: remove, dueAt: remove, lastError: result.code ?? remove };
            if (result.kind === 'accepted') {
                Object.assign(patch, { state: 'accepted', providerMessageId: result.id,
                    acceptedAt: now(), receipt: 'unknown' });
            } else if (result.kind === 'blocked') {
                Object.assign(patch, { state: 'retry', attemptCount: work.attemptCount - 1, dueAt: now() + minute });
            } else if (result.kind === 'retry' && work.attemptCount < maxAttempts) {
                const firstDelay = result.code === 'fcm-http-429' ? minute : 5000;
                const backoff = firstDelay * 2 ** (work.attemptCount - 1);
                const due = now() + Math.max(backoff, result.retryMs ?? 0) + Math.floor(random() * 1000);
                Object.assign(patch, due < expiration(work.event) ? { state: 'retry', dueAt: due } : { state: 'expired' });
            } else {
                patch.state = result.kind === 'unknown' ? 'submissionUnknown' : 'failed';
            }
            if (result.kind === 'unregistered') {
                const current = await tx.get(work.registration.ref);
                if (current.get('uid') === work.registration.get('uid') &&
                    current.get('updatedAt') === work.registration.get('updatedAt')) tx.delete(current.ref);
            }
            tx.update(ref, patch);
        });
    }

    async function deliver(ref) {
        const work = await claim(ref);
        if (!work) return;
        const { event, match, registration } = work;
        const status = match.removed ? 'Scope correction' : ({
            Updated: 'Updated', Cancelled: 'Retracted', Retracted: 'Retracted', Resolved: 'Resolved'
        }[event.action] ?? event.announcementType);
        const time = Date.parse(event.effectiveFrom || event.committedAt);
        const day = manilaDate.format(time);
        const emergency = event.category === 'emergencies';
        const message = {
            token: registration.get('token'),
            notification: {
                title: (status + ' · ' + event.title).slice(0, 200),
                body: (event.organizationName + ' · ' + match.label + ' · ' + day +
                    (match.removed ? ' · No longer applies to this scope' : '')).slice(0, 300)
            },
            data: {
                category: event.category, announcementId: event.announcementId, organizationId: event.organizationId,
                version: String(event.version), lifecycle: event.lifecycle
            },
            android: {
                priority: emergency ? 'HIGH' : 'NORMAL',
                ttl: Math.max(0, Math.floor((expiration(event) - now()) / 1000)) + 's',
                notification: { channel_id: emergency ? 'emergency_alerts' : 'class_updates', tag: event.announcementId }
            }
        };
        const result = await send(message);
        await finish(ref, work, result);
        if (result.kind === 'blocked') {
            throw Object.assign(new Error('The backend credential needs Firebase Cloud Messaging send access.'), {
                code: result.code
            });
        }
    }

    return async function processAndroidPush() {
        for (let page = 0; page < 4; page++) {
            const pending = await events.where('dispatchAt', '>=', startAt).where('dispatchAt', '<=', now())
                .orderBy('dispatchAt').limit(1).get();
            if (pending.empty) break;
            await fanOut(pending.docs[0].ref);
        }
        const queue = await deliveries.where('dueAt', '<=', now()).orderBy('dueAt').limit(40).get();
        for (let i = 0; i < queue.docs.length; i += 8) {
            const results = await Promise.allSettled(queue.docs.slice(i, i + 8).map(doc => deliver(doc.ref)));
            const failed = results.find(result => result.status === 'rejected');
            if (failed) throw failed.reason;
        }
    };
}

function createFcmSender({ projectId, credential, fetchRequest = fetch, now = Date.now }) {
    const url = 'https://fcm.googleapis.com/v1/projects/' + encodeURIComponent(projectId) + '/messages:send';
    return async message => {
        let accessToken;
        try {
            accessToken = (await credential.getAccessToken()).access_token;
        } catch {
            return { kind: 'blocked', code: 'fcm-credential-unavailable' };
        }
        let response;
        try {
            response = await fetchRequest(url, {
                method: 'POST', headers: { Authorization: 'Bearer ' + accessToken, 'Content-Type': 'application/json' },
                body: JSON.stringify({ message }), signal: AbortSignal.timeout(12_000)
            });
        } catch {
            return { kind: 'unknown', code: 'fcm-response-unavailable' };
        }
        const body = await response.json().catch(() => ({}));
        if (response.ok) {
            return typeof body?.name === 'string' ? { kind: 'accepted', id: body.name } :
                { kind: 'unknown', code: 'fcm-message-id-unavailable' };
        }
        const details = body?.error?.details;
        const detail = Array.isArray(details) ? details.find(item =>
            item?.['@type'] === 'type.googleapis.com/google.firebase.fcm.v1.FcmError')?.errorCode : undefined;
        if (detail === 'UNREGISTERED') return { kind: 'unregistered', code: 'fcm-unregistered' };
        if (detail === 'SENDER_ID_MISMATCH') return { kind: 'failed', code: 'fcm-sender-mismatch' };
        if ([401, 403].includes(response.status)) return { kind: 'blocked', code: 'fcm-permission-denied' };
        const code = 'fcm-http-' + response.status;
        if (![429, 500, 502, 503, 504].includes(response.status)) return { kind: 'failed', code };
        const header = response.headers.get('retry-after');
        const delay = header && /^\d+$/.test(header) ? Number(header) * 1000 : Date.parse(header) - now();
        return { kind: 'retry', code, retryMs: Math.max(response.status === 429 ? minute : 0,
            Number.isFinite(delay) ? delay : 0) };
    };
}

module.exports = { createAndroidPushWorker, createFcmSender };

const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');
const { createHash, createHmac, timingSafeEqual } = require('node:crypto');
const { initializeApp } = require('firebase-admin/app');
const { createSystemAdmin } = require('./system-admin.cjs');
const { campusRecord, createCampusDirectory } = require('./campus-directory.cjs');
const { createStudentApi } = require('./student-api.cjs');
const { createCoAdmins } = require('./co-admins.cjs');
const { createPushNotifications } = require('./push-notifications.cjs');
const { createAndroidPushWorker, createFcmSender } = require('./android-push-worker.cjs');

const SESSION_SECONDS = 3600;
const MAX_FAILED_SIGN_INS = 5;
const SIGN_IN_LOCK_MS = 15 * 60 * 1000;
const COOKIE = '__session';
const SCHOOL_ROLES = ['organization_owner', 'organization_admin'];
const DELIVERY_MODES = ['face_to_face', 'online', 'both'];
const NOTICE_REASONS = ['Typhoon signal', 'Heavy rain', 'Flooding', 'Power interruption', 'Transport strike', 'Holiday', 'Other'];
const INTERVAL_TYPES = ['General notice', 'Class suspension', 'Partial class suspension'];
const NOTICE_TYPES = [...INTERVAL_TYPES, 'Resumption', 'Emergency', 'Weather advisory'];
const CLASS_TYPES = ['Class suspension', 'Partial class suspension', 'Resumption'];
const PHT_MIDNIGHT = /T16:00:00\.000Z$/;
const LEVEL_IDS = {
    'Pre-school': 'preschool',
    Elementary: 'elementary',
    'Junior High': 'jhs',
    'Senior High': 'shs',
    College: 'college',
    Graduate: 'graduate'
};

class RequestError extends Error {
    constructor(status, message) {
        super(message);
        this.status = status;
    }
}

function json(res, status, value) {
    res.writeHead(status, {
        'Content-Type': 'application/json; charset=utf-8',
        'Cache-Control': 'no-store',
        'X-Content-Type-Options': 'nosniff'
    }).end(JSON.stringify(value));
}

async function readJson(req, studentRequest = false) {
    if ((!studentRequest && req.headers['x-ready-to-go'] !== '1') ||
        req.headers['content-type']?.split(';')[0] !== 'application/json') {
        if (studentRequest) throw new RequestError(400, 'Enter valid request data.');
        throw new RequestError(403, 'The request must come from the dashboard.');
    }
    const maxBytes = 8192;
    let input = req.body;
    if (input !== undefined) {
        if ((req.rawBody?.length ?? Buffer.byteLength(JSON.stringify(input))) > maxBytes) {
            throw new RequestError(413, 'Request is too large.');
        }
    } else {
        const chunks = [];
        let size = 0;
        for await (const chunk of req) {
            size += chunk.length;
            if (size <= maxBytes) chunks.push(chunk);
        }
        if (size > maxBytes) throw new RequestError(413, 'Request is too large.');
        try {
            input = JSON.parse(Buffer.concat(chunks).toString('utf8'));
        } catch {
            throw new RequestError(400, 'Enter valid request data.');
        }
    }
    if (!input || typeof input !== 'object' || Array.isArray(input)) {
        throw new RequestError(400, 'Enter valid request data.');
    }
    return input;
}

function isRecordId(value) {
    return typeof value === 'string' && /^[a-zA-Z0-9_-]{1,128}$/.test(value);
}

function scopedIds(value) {
    return Array.isArray(value) && value.length > 0
        && new Set(value).size === value.length;
}

function isUtcInstant(value) {
    return typeof value === 'string' && /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/.test(value) &&
        Number.isFinite(Date.parse(value)) && new Date(value).toISOString() === value;
}

function parseAnnouncement(input) {
    const { requestId, type, title, details, campusIds, levels, mode, reason, otherReason, effectiveFrom, effectiveUntil,
        arrangement, window, schoolSectors, jurisdictionId, neutralResumption } = input;
    const draft = input.draft === true;
    const publishAt = input.publishAt || '';
    if (!NOTICE_TYPES.includes(type) || publishAt && (draft || !isUtcInstant(publishAt))) {
        throw new RequestError(400, 'Choose a supported announcement type and a valid publication time.');
    }
    if (typeof requestId !== 'string' || !/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(requestId)) {
        throw new RequestError(400, 'Invalid publication request.');
    }
    if (typeof title !== 'string' || title.length > 240 || typeof details !== 'string' || details.length > 2000 ||
        !draft && (!title.trim() || !details.trim())) {
        throw new RequestError(400, 'Enter a title and a message up to 2,000 characters.');
    }
    if (!Array.isArray(campusIds) || new Set(campusIds).size !== campusIds.length || !campusIds.every(isRecordId) ||
        !Array.isArray(levels) || !draft && !scopedIds(levels) || new Set(levels).size !== levels.length ||
        !levels.every(level => typeof level === 'string' && Object.hasOwn(LEVEL_IDS, level))) {
        throw new RequestError(400, 'Choose valid campuses and education levels.');
    }
    if (type === 'General notice' ? !DELIVERY_MODES.includes(mode) : mode !== 'All') {
        throw new RequestError(400, 'Choose a valid delivery scope.');
    }
    const reasons = type === 'Weather advisory' ? ['Typhoon signal', 'Heavy rain', 'Flooding', 'Other'] : NOTICE_REASONS;
    if ((type === 'Resumption' ? !!reason : (!draft || reason) && !reasons.includes(reason)) ||
        (reason === 'Other' && (typeof otherReason !== 'string' || !draft && !otherReason.trim() || otherReason.length > 500))) {
        throw new RequestError(400, 'Choose a valid reason. Enter a reason when selecting Other.');
    }
    if (INTERVAL_TYPES.includes(type)) {
        if ((!draft || effectiveFrom) && !isUtcInstant(effectiveFrom) || (!draft || effectiveUntil) && !isUtcInstant(effectiveUntil)) {
            throw new RequestError(400, 'Enter a valid effective start and end in UTC.');
        }
        if (effectiveFrom && effectiveUntil && effectiveUntil <= effectiveFrom) throw new RequestError(400, 'End time must be after start time.');
    } else if (effectiveFrom || effectiveUntil) {
        throw new RequestError(400, 'This announcement type uses its publication time.');
    }
    if (type === 'Class suspension') {
        if (!['full_suspension', 'online_asynchronous', 'online_synchronous'].includes(arrangement) ||
            !['Whole day', 'Custom'].includes(window) || effectiveFrom && !PHT_MIDNIGHT.test(effectiveFrom) ||
            effectiveUntil && !PHT_MIDNIGHT.test(effectiveUntil) ||
            window === 'Whole day' && effectiveFrom && effectiveUntil && Date.parse(effectiveUntil) - Date.parse(effectiveFrom) !== 86400000) {
            throw new RequestError(400, 'Choose a class arrangement and whole Philippine calendar days.');
        }
    } else if (arrangement != null || type === 'Resumption' && neutralResumption !== true) {
        throw new RequestError(400, 'This announcement type requires a neutral arrangement.');
    }
    const sectors = schoolSectors ?? [];
    if (!Array.isArray(sectors) || new Set(sectors).size !== sectors.length || sectors.some(s => !['public', 'private'].includes(s))) {
        throw new RequestError(400, 'Choose valid school types.');
    }
    return {
        requestId, type, title: title.trim() || 'Untitled draft', details: details.trim(), campusIds: [...campusIds].sort(),
        levels: [...levels].sort(), mode, reason: reason || '', otherReason: reason === 'Other' ? otherReason.trim() : '',
        effectiveFrom: effectiveFrom || '', effectiveUntil: effectiveUntil || '',
        ...(arrangement ? { arrangement, window } : {}), ...(type === 'Resumption' ? { neutralResumption: true } : {}),
        schoolSectors: [...sectors].sort(), jurisdictionId: jurisdictionId || '',
        ...(draft ? { draft } : {}), ...(publishAt ? { publishAt } : {})
    };
}

function createAdminApi({ projectId, authEmulatorHost, webApiKey, sessionSecret, pushStartAt }) {
    if (authEmulatorHost === '127.0.0.1:9099' && projectId === 'demo-ready-to-go') {
        sessionSecret ||= 'ready-to-go-local-emulator-session-key';
    }
    if (typeof sessionSecret !== 'string' || Buffer.byteLength(sessionSecret) < 32) {
        throw new Error('Set RTG_ADMIN_SESSION_SECRET to at least 32 bytes.');
    }
    const app = initializeApp({ projectId }, 'ready-to-go-admin');
    const auth = getAuth(app);
    const db = getFirestore(app);
    const system = createSystemAdmin({ db, auth, RequestError });
    const directory = createCampusDirectory({ db, RequestError, authorize, membership, levelIds: LEVEL_IDS });
    const student = createStudentApi({ db, RequestError, levelIds: LEVEL_IDS, isRecordId });
    const push = createPushNotifications({ db, RequestError, levelIds: LEVEL_IDS, isRecordId });
    const coAdmins = createCoAdmins({ db, auth, RequestError, authorize, membership, authEmulatorHost, webApiKey });
    const schedules = db.collection('scheduledAnnouncements');
    const digest = (purpose, value) => createHmac('sha256', sessionSecret).update(purpose + ':' + value).digest();
    const sessionCookie = (value, maxAge) => [
        COOKIE + '=' + value, 'Path=/api/admin', 'HttpOnly', 'SameSite=Strict',
        'Max-Age=' + maxAge, ...(authEmulatorHost ? [] : ['Secure'])
    ].join('; ');

    function sessionToken(req) {
        const cookie = (req.headers.cookie || '').split(/;\s*/).find(value => value.startsWith(COOKIE + '='));
        const [signature, token] = (cookie?.slice(COOKIE.length + 1) || '').split('~');
        if (!token || !/^[0-9a-f]{64}$/.test(signature) ||
            !timingSafeEqual(Buffer.from(signature, 'hex'), digest('session', token))) {
            throw new RequestError(401, 'Sign in to continue.');
        }
        return token;
    }

    function checkLock(attempts, now) {
        if (attempts?.lockedUntil > now) {
            throw new RequestError(429, 'Too many attempts. Try again later.');
        }
    }

    async function finishSignInAttempt(ref, succeeded) {
        return db.runTransaction(async tx => {
            const attempts = (await tx.get(ref)).data();
            const now = Date.now();
            checkLock(attempts, now);
            if (succeeded) {
                if (attempts) tx.delete(ref);
                return false;
            }
            const failures = (attempts?.lockedUntil ? 0 : attempts?.failures || 0) + 1;
            const locked = failures >= MAX_FAILED_SIGN_INS;
            tx.set(ref, { failures, lockedUntil: locked ? now + SIGN_IN_LOCK_MS : 0 });
            return locked;
        });
    }

    function membership(tx, identity) {
        return tx.get(db.collection('adminMemberships').doc(identity.uid)).then(doc => doc.data());
    }

    async function authorize(tx, member) {
        const type = member?.role === 'lgu_admin' ? 'lgu' : SCHOOL_ROLES.includes(member?.role) ? 'school' : '';
        if (!member || member.status !== 'Active' || !type ||
            !isRecordId(member.orgId) || typeof member.name !== 'string' || !member.name.trim()) {
            throw new RequestError(403, 'This account does not have access to an active organization workspace.');
        }
        const ref = db.collection('organizations').doc(member.orgId);
        const org = (await tx.get(ref)).data();
        if (org?.type === type && org.accountStatus === 'suspended') {
            const reason = typeof org.suspensionReason === 'string' ? org.suspensionReason.trim() : '';
            throw new RequestError(403, reason ? 'Your organization is suspended. ' + reason : 'Your organization is suspended.');
        }
        if (!org || org.type !== type || org.accountStatus !== 'active' ||
            org.verificationStatus !== 'verified' || typeof org.name !== 'string' || !org.name.trim()) {
            throw new RequestError(403, 'This account does not have access to a verified organization workspace.');
        }
        return { member, org, ref };
    }

    function workspace(identity, signingIn = false) {
        return db.runTransaction(async tx => {
            const member = await membership(tx, identity);
            if (member?.role === 'system_admin' && member.status === 'Active')
                return system.workspace(tx, identity, member);
            const accepting = coAdmins.acceptance(identity, member, signingIn);
            const { org, ref } = await authorize(tx, accepting ? { ...member, status: 'Active' } : member);
            const [campuses, announcements, events, team] = await Promise.all([
                tx.get(ref.collection('campuses')),
                tx.get(ref.collection('announcements').orderBy('createdAt', 'desc')),
                tx.get(ref.collection('audit').orderBy('at', 'desc')),
                coAdmins.list(tx, ref.id, identity.uid)
            ]);
            if (accepting || signingIn && !member.setupCompletedAt) {
                tx.update(db.collection('adminMemberships').doc(identity.uid), { setupCompletedAt: new Date().toISOString(),
                    ...(accepting ? { status: 'Active' } : {}) });
                if (accepting) coAdmins.audit(tx, ref, identity, member, 'Accepted co-admin invitation', identity.uid, member.email);
            }
            const organization = {
                id: ref.id,
                name: org.name,
                displayName: org.displayName || org.name,
                type: org.type,
                ...(org.jurisdictionId ? { jurisdictionId: org.jurisdictionId } : {}),
                ...(['public', 'private'].includes(org.schoolSector) ? { schoolSector: org.schoolSector } : {}),
                verified: true, status: 'verified', accountStatus: 'active', verificationStatus: 'verified'
            };
            return {
                session: {
                    uid: identity.uid, orgId: ref.id, displayName: member.name,
                    email: identity.email || '', role: member.role, devOnly: false
                },
                organization,
                store: {
                    version: 1,
                    organization: { ...organization, isPreview: false },
                    campuses: campuses.docs.map(campusRecord),
                    announcements: announcements.docs.map(doc => doc.data().notice),
                    events: events.docs.map(doc => doc.data()),
                    members: accepting ? team.map(m => m.id === identity.uid ? { ...m, status: 'Active' } : m) : team,
                    sampleReceiptCount: 0
                }
            };
        }, signingIn ? undefined : { readOnly: true });
    }

    async function verify(token) {
        if (!token || typeof token !== 'string') throw new RequestError(401, 'Sign in to continue.');
        try {
            return await auth.verifyIdToken(token, true);
        } catch (error) {
            if (['auth/argument-error', 'auth/id-token-expired', 'auth/id-token-revoked', 'auth/user-disabled', 'auth/user-not-found'].includes(error.code)) {
                throw new RequestError(401, 'Your session is no longer valid. Sign in again.');
            }
            throw error;
        }
    }

    async function signIn({ email, password }) {
        if (typeof email !== 'string' || email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim()) || typeof password !== 'string' ||
            !password || password.length > 4096) {
            throw new RequestError(400, 'Enter your email and password.');
        }
        if (!authEmulatorHost && !webApiKey) throw new RequestError(503, 'Firebase sign-in is unavailable.');
        const normalizedEmail = email.trim().toLowerCase();
        const attempts = db.collection('adminSignInAttempts').doc(digest('login', normalizedEmail).toString('hex'));
        checkLock((await attempts.get()).data(), Date.now());
        const base = authEmulatorHost ? 'http://' + authEmulatorHost + '/identitytoolkit.googleapis.com' : 'https://identitytoolkit.googleapis.com';
        const url = new URL(base + '/v1/accounts:signInWithPassword');
        url.searchParams.set('key', authEmulatorHost ? 'demo-api-key' : webApiKey);
        const response = await fetch(url, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ email: normalizedEmail, password, returnSecureToken: true }),
            signal: AbortSignal.timeout(10000)
        });
        if (response.status === 429) throw new RequestError(429, 'Too many attempts. Try again later.');
        const result = await response.json();
        if (!response.ok) {
            if (result.error?.message === 'TOO_MANY_ATTEMPTS_TRY_LATER') {
                throw new RequestError(429, 'Too many attempts. Try again later.');
            }
            if (response.status === 400) {
                if (await finishSignInAttempt(attempts, false)) {
                    throw new RequestError(429, 'Too many attempts. Try again later.');
                }
                throw new RequestError(401, 'Email or password is incorrect.');
            }
            throw new RequestError(503, 'Firebase sign-in is unavailable.');
        }
        await finishSignInAttempt(attempts, true);
        return result.idToken;
    }

    async function publish(identity, input, existingId, cancel = false, job = null) {
        const expected = input.version;
        if (existingId && (!Number.isSafeInteger(expected) || expected < 1)) {
            throw new RequestError(400, 'Refresh the announcement and try again.');
        }
        const data = cancel ? null : parseAnnouncement(input);
        const fingerprint = data && createHash('sha256').update(JSON.stringify(data)).digest('hex');
        let legacyFingerprint;
        if (data?.type === 'General notice' && !data.draft && !data.publishAt && !data.jurisdictionId && !data.schoolSectors.length) {
            const { requestId, title, details, campusIds, levels, mode, reason, otherReason, effectiveFrom, effectiveUntil } = data;
            legacyFingerprint = createHash('sha256').update(JSON.stringify({ requestId, title, details,
                campusIds, levels, mode, reason, otherReason, effectiveFrom, effectiveUntil })).digest('hex');
        }
        const id = existingId || 'notice_' + createHash('sha256').update(identity.uid + ':' + data.requestId).digest('hex');
        return db.runTransaction(async tx => {
            const member = await membership(tx, identity);
            const { ref, org } = await authorize(tx, member);
            if (job && job.orgId !== ref.id) throw new RequestError(403, 'The original organization is unavailable.');
            const noticeRef = ref.collection('announcements').doc(id);
            const existing = (await tx.get(noticeRef)).data();
            const firstEvent = ref.collection('audit').doc(id + '_v1');
            if (existing && !existingId) {
                if (existing.requestFingerprint !== fingerprint && (!legacyFingerprint || existing.requestFingerprint !== legacyFingerprint)) {
                    throw new RequestError(409, 'This publication request was already used.');
                }
                return existing.originalResult || { notice: existing.notice, event: (await tx.get(firstEvent)).data() };
            }
            const previous = existing?.notice;
            const version = existingId ? expected + 1 : 1;
            const eventRef = ref.collection('audit').doc(id + '_v' + version);
            const jobRef = schedules.doc(id);
            const now = new Date().toISOString();
            if (job) {
                const current = (await tx.get(jobRef)).data();
                if (current?.version !== job.version || current.dueAt !== job.dueAt || current.dueAt > Date.now()) return null;
            }
            if (existingId) {
                if (!previous) throw new RequestError(404, 'This announcement is unavailable.');
                const mutation = existing.lastChange;
                if (mutation?.version === version && mutation.actorUid === identity.uid &&
                    mutation.fingerprint === fingerprint) {
                    return { notice: previous, event: (await tx.get(eventRef)).data() };
                }
                const editable = previous.lifecycle === 'draft' ? !cancel : previous.lifecycle === 'published' &&
                    previous.type !== 'Resumption' && (!data || data.type === previous.type && !data.draft) &&
                    (!previous.effectiveUntil || previous.effectiveUntil > now);
                const scheduledEdit = previous.lifecycle === 'scheduled' &&
                    (job || cancel || data.publishAt && !data.draft);
                if ((!editable && !scheduledEdit) || previous.version !== expected ||
                    previous.lifecycle === 'published' && data?.publishAt || job && previous.lifecycle !== 'scheduled') {
                    throw new RequestError(409, 'This announcement changed or is no longer editable. Refresh and try again.');
                }
            }
            if (data?.publishAt && (data.publishAt <= now || data.effectiveUntil && data.publishAt >= data.effectiveUntil)) {
                throw new RequestError(400, 'Schedule publication in the future, before the effective period ends.');
            }
            if (job && data.effectiveUntil && data.effectiveUntil <= now) {
                throw new RequestError(409, 'The effective period ended before publication.');
            }
            if (data && org.type === 'school') {
                if (data.jurisdictionId || data.schoolSectors.length || !data.draft && !data.campusIds.length) {
                    throw new RequestError(400, 'Choose campuses belonging to your school.');
                }
                const campuses = data.campusIds.length ? await tx.getAll(...data.campusIds.map(id => ref.collection('campuses').doc(id))) : [];
                const records = campuses.map(doc => doc.data());
                if (records.some(c => c?.active !== true || !Array.isArray(c.levels)) ||
                    !data.draft && (data.levels.some(level => !records.some(c => c.levels.includes(level))) ||
                    records.some(c => !data.levels.some(level => c.levels.includes(level))))) {
                    throw new RequestError(400, 'Choose active campuses that offer the selected education levels.');
                }
            }
            if (data && org.type === 'lgu') {
                if (data.campusIds.length || !org.jurisdictionId || data.jurisdictionId !== org.jurisdictionId) {
                    throw new RequestError(403, 'Only your authorized city or municipality can be targeted.');
                }
                if (!data.schoolSectors.length) throw new RequestError(400, 'Choose valid school types.');
            }
            if (data && !data.draft && CLASS_TYPES.includes(data.type) && data.type !== 'Resumption') {
                const published = await tx.get(ref.collection('announcements').where('notice.lifecycle', '==', 'published'));
                const conflict = published.docs.some(doc => {
                    const notice = doc.get('notice');
                    const coverage = org.type === 'school' ? notice.campusIds : notice.schoolSectors;
                    const proposedCoverage = org.type === 'school' ? data.campusIds : data.schoolSectors;
                    return doc.id !== id && CLASS_TYPES.includes(notice.type) && notice.effectiveFrom < data.effectiveUntil &&
                        data.effectiveFrom < notice.effectiveUntil && notice.levels?.some(level => data.levels.includes(level)) &&
                        coverage?.some(target => proposedCoverage.includes(target));
                });
                if (conflict) throw new RequestError(409, 'An existing class announcement overlaps this scope and time. Edit it first.');
            }
            const state = cancel ? (previous.type === 'Emergency' && previous.lifecycle === 'published' ? 'resolved' : 'cancelled') :
                data.draft ? 'draft' : data.publishAt ? 'scheduled' : 'published';
            const action = { cancelled: 'Cancelled', resolved: 'Resolved', draft: 'Saved draft', scheduled: 'Scheduled',
                published: previous?.lifecycle === 'published' ? 'Updated' : 'Posted' }[state];
            const notice = cancel ? { ...previous, lifecycle: state } : {
                id, orgId: ref.id, title: data.title, type: data.type,
                details: data.details, reason: data.reason, otherReason: data.otherReason, sourceUrl: '',
                campusIds: data.campusIds, levels: data.levels, mode: data.mode,
                ...(org.type === 'lgu' ? { jurisdictionId: org.jurisdictionId, schoolSectors: data.schoolSectors } : {}),
                scope: { kind: org.type, organizationId: ref.id,
                    ...(org.type === 'lgu' ? { jurisdictionId: org.jurisdictionId, schoolSectors: data.schoolSectors } : { campusIds: data.campusIds }),
                    levelIds: data.levels.map(level => LEVEL_IDS[level]), deliveryMode: data.mode },
                ...(data.arrangement ? { arrangement: data.arrangement } : {}),
                ...(data.neutralResumption ? { neutralResumption: true, ...(state === 'published' ? { statusEventAt: now } : {}) } : {}),
                window: data.window || (INTERVAL_TYPES.includes(data.type) ? 'Custom' : ''),
                effectiveFrom: data.effectiveFrom, effectiveUntil: data.effectiveUntil,
                publishAt: data.publishAt || (job || previous?.lifecycle === 'published' ? previous.publishAt : ''),
                createdAt: previous?.createdAt || now, publishedAt: state === 'published' ? previous?.publishedAt || now : '',
                modelVersion: 4, lifecycle: state
            };
            Object.assign(notice, { updatedAt: now, version, revisions: [...(previous?.revisions ?? []), {
                version, at: now, actor: member.name, summary: action, details: notice.details,
                ...(previous ? { previousSnapshot: {
                    title: previous.title, reason: previous.reason, otherReason: previous.otherReason,
                    type: previous.type, mode: previous.mode, window: previous.window, scope: previous.scope,
                    effectiveFrom: previous.effectiveFrom, effectiveUntil: previous.effectiveUntil,
                    publishedAt: previous.publishedAt, modelVersion: previous.modelVersion
                } } : {})
            }] });
            const event = {
                id: eventRef.id, at: now, actor: member.name, actorUid: identity.uid, action,
                record: notice.title, recordId: id, announcementType: notice.type, noticeVersion: version
            };
            if (existingId) tx.update(noticeRef, { notice, lastChange: { version, actorUid: identity.uid, fingerprint },
                ...(existing.originalResult ? {} : { originalResult: { notice: previous, event: (await tx.get(firstEvent)).data() } }) });
            else tx.create(noticeRef, { notice, requestFingerprint: fingerprint, createdAt: now });
            if (state === 'scheduled') tx.set(jobRef, { orgId: ref.id, actorUid: identity.uid, version,
                dueAt: Date.parse(data.publishAt), input: { ...data, publishAt: '' } });
            else if (previous?.lifecycle === 'scheduled') tx.delete(jobRef);
            tx.create(eventRef, event);
            push.enqueue(tx, { notice, previous, organizationName: org.name, action });
            return { notice, event };
        });
    }

    async function processDuePublications() {
        const due = await schedules.where('dueAt', '<=', Date.now()).orderBy('dueAt').limit(20).get();
        for (const scheduled of due.docs) {
            const job = scheduled.data();
            try {
                const user = await auth.getUser(job.actorUid);
                if (user.disabled) throw new RequestError(403, 'The scheduling account has been disabled.');
                await publish({ uid: user.uid }, { ...job.input, version: job.version }, scheduled.id, false, job);
            } catch (error) {
                if (!(error instanceof RequestError) && error.code !== 'auth/user-not-found') throw error;
                await db.runTransaction(async tx => {
                    const ref = db.collection('organizations').doc(job.orgId);
                    const noticeRef = ref.collection('announcements').doc(scheduled.id);
                    const [currentJob, currentNotice] = await tx.getAll(scheduled.ref, noticeRef);
                    if (currentJob.get('version') !== job.version) return;
                    const notice = currentNotice.get('notice');
                    if (notice?.lifecycle === 'scheduled' && notice.version === job.version) {
                        const at = new Date().toISOString();
                        const version = notice.version + 1;
                        const eventRef = ref.collection('audit').doc(scheduled.id + '_v' + version);
                        const action = 'Scheduled publication failed';
                        const details = error instanceof RequestError ? error.message : 'The scheduling account no longer exists.';
                        tx.update(noticeRef, { notice: { ...notice, version, lifecycle: 'cancelled', updatedAt: at,
                            revisions: [...notice.revisions, { version, at, actor: 'System', summary: action, details }] } });
                        tx.create(eventRef, { id: eventRef.id, at, actor: 'System', actorUid: job.actorUid, action,
                            record: notice.title, recordId: notice.id, announcementType: notice.type, noticeVersion: version });
                    }
                    tx.delete(scheduled.ref);
                });
            }
        }
    }

    const handler = async (req, res) => {
        try {
            const url = new URL(req.url, 'http://localhost');
            const path = url.pathname;
            if (path === '/v1/student/push-registration') {
                res.setHeader('Access-Control-Allow-Origin', '*');
                if (req.method === 'OPTIONS') {
                    res.writeHead(204, {
                        'Access-Control-Allow-Headers': 'Authorization, Content-Type',
                        'Access-Control-Allow-Methods': 'PUT, DELETE, OPTIONS'
                    }).end();
                    return;
                }
                if (['PUT', 'DELETE'].includes(req.method)) {
                    const token = /^Bearer ([^\s]+)$/.exec(req.headers.authorization || '')?.[1];
                    const identity = await verify(token);
                    await push.changeRegistration(identity, await readJson(req, true), req.method === 'DELETE');
                    return json(res, 200, {});
                }
            }
            if (req.method === 'GET' && ['/v1/schools', '/v1/student/status', '/v1/student/announcements'].includes(path)) {
                res.setHeader('Access-Control-Allow-Origin', '*');
                return json(res, 200, path === '/v1/schools' ? await directory.list() : await student.respond(url));
            }
            const coAdmin = /^\/api\/admin\/co-admins(?:\/([A-Za-z0-9_-]{1,128})(\/resend)?)?$/.exec(path);
            if (coAdmin && (coAdmin[1] && !coAdmin[2] ? req.method === 'DELETE' : req.method === 'POST')) {
                const identity = await verify(sessionToken(req));
                const input = await readJson(req);
                if (!coAdmin[1]) return json(res, 201, await coAdmins.invite(identity, input));
                const result = coAdmin[2] ? await coAdmins.resend(identity, coAdmin[1]) : await coAdmins.revoke(identity, coAdmin[1]);
                return json(res, 200, result);
            }
            const campus = /^\/api\/admin\/campuses(?:\/([A-Za-z0-9_-]{1,128}))?$/.exec(path);
            if (campus && (campus[1] ? ['PATCH', 'DELETE'].includes(req.method) : req.method === 'POST')) {
                const identity = await verify(sessionToken(req));
                const result = await directory.change(identity, campus[1], await readJson(req), req.method === 'DELETE');
                return json(res, campus[1] ? 200 : 201, result);
            }
            const announcement = /^\/api\/admin\/announcements\/([A-Za-z0-9_-]{1,128})$/.exec(path);
            if (announcement && ['PATCH', 'DELETE'].includes(req.method)) {
                const identity = await verify(sessionToken(req));
                return json(res, 200, await publish(identity, await readJson(req), announcement[1], req.method === 'DELETE'));
            }
            if (path === '/api/admin/session' && req.method === 'POST') {
                const idToken = await signIn(await readJson(req));
                const data = await workspace(await verify(idToken), true);
                res.setHeader('Set-Cookie', sessionCookie(digest('session', idToken).toString('hex') + '~' + idToken, SESSION_SECONDS));
                return json(res, 200, data);
            }
            if (path === '/api/admin/session' && req.method === 'DELETE') {
                await readJson(req);
                res.setHeader('Set-Cookie', sessionCookie('', 0));
                return json(res, 200, {});
            }
            const systemChange = /^\/api\/admin\/system\/(organizations|schools|members)\/([A-Za-z0-9_-]+)$/.exec(path);
            const provisionPath = ['/api/admin/system/organization-admins', '/api/admin/system/school-admins'].includes(path);
            if (provisionPath && req.method === 'POST' ||
                systemChange && req.method === 'PATCH') {
                const identity = await verify(sessionToken(req));
                await system.requireAccess(identity);
                const input = await readJson(req);
                if (!systemChange) return json(res, 201, await system.provision(identity, input));
                const change = systemChange[1] === 'members' ? system.changeAccess : system.changeOrganization;
                return json(res, 200, await change(identity, systemChange[2], input));
            }
            if (path === '/api/admin/session' && req.method === 'GET' ||
                path === '/api/admin/announcements' && req.method === 'POST') {
                const identity = await verify(sessionToken(req));
                if (path === '/api/admin/session') return json(res, 200, await workspace(identity));
                return json(res, 201, await publish(identity, await readJson(req)));
            }
            return json(res, 404, { error: 'This endpoint is unavailable.' });
        } catch (error) {
            if (error instanceof RequestError) return json(res, error.status, { error: error.message });
            console.error('Ready to Go admin API failed', error.code || error.name);
            return json(res, 503, { error: 'The workspace is unavailable. Try again.' });
        }
    };
    handler.processDuePublications = processDuePublications;
    if (!authEmulatorHost && Number.isFinite(pushStartAt)) {
        handler.processAndroidPush = createAndroidPushWorker({
            db, startAt: pushStartAt, levelIds: LEVEL_IDS,
            send: createFcmSender({ projectId, credential: app.options.credential })
        });
    }
    return handler;
}

module.exports = { createAdminApi };

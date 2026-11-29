const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');
const { createHash, createHmac, timingSafeEqual } = require('node:crypto');
const { initializeApp } = require('firebase-admin/app');
const { createSystemAdmin } = require('./system-admin.cjs');

const SESSION_SECONDS = 3600;
const MAX_FAILED_SIGN_INS = 5;
const SIGN_IN_LOCK_MS = 15 * 60 * 1000;
const COOKIE = '__session';
const SCHOOL_ROLES = ['organization_owner', 'organization_admin'];
const DELIVERY_MODES = ['face_to_face', 'online', 'both'];
const NOTICE_REASONS = ['Typhoon signal', 'Heavy rain', 'Flooding', 'Power interruption', 'Transport strike', 'Holiday', 'Other'];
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

async function readJson(req) {
    if (req.headers['x-ready-to-go'] !== '1' ||
        req.headers['content-type']?.split(';')[0] !== 'application/json') {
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
    const { requestId, title, details, campusIds, levels, mode, reason, otherReason, effectiveFrom, effectiveUntil } = input;
    if (input.type !== 'General notice' || input.publishAt) {
        throw new RequestError(400, 'This workspace currently supports immediate general notices.');
    }
    if (typeof requestId !== 'string' || !/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(requestId)) {
        throw new RequestError(400, 'Invalid publication request.');
    }
    if (typeof title !== 'string' || !title.trim() ||
        typeof details !== 'string' || !details.trim() || details.length > 2000) {
        throw new RequestError(400, 'Enter a title and a message up to 2,000 characters.');
    }
    if (!scopedIds(campusIds) || !campusIds.every(isRecordId) ||
        !scopedIds(levels) || !levels.every(level => typeof level === 'string' && Object.hasOwn(LEVEL_IDS, level))) {
        throw new RequestError(400, 'Choose valid campuses and education levels.');
    }
    if (!DELIVERY_MODES.includes(mode)) {
        throw new RequestError(400, 'Choose face-to-face, online, or both.');
    }
    if (!NOTICE_REASONS.includes(reason) ||
        (reason === 'Other' && (typeof otherReason !== 'string' || !otherReason.trim()))) {
        throw new RequestError(400, 'Choose a valid reason. Enter a reason when selecting Other.');
    }
    if (!isUtcInstant(effectiveFrom) || !isUtcInstant(effectiveUntil)) {
        throw new RequestError(400, 'Enter a valid effective start and end in UTC.');
    }
    if (effectiveUntil <= effectiveFrom) {
        throw new RequestError(400, 'End time must be after start time.');
    }
    return {
        requestId, title: title.trim(), details: details.trim(), campusIds: [...campusIds].sort(),
        levels: [...levels].sort(), mode, reason, otherReason: reason === 'Other' ? otherReason.trim() : '',
        effectiveFrom, effectiveUntil
    };
}

function createAdminApi({ projectId, authEmulatorHost, webApiKey, sessionSecret }) {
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
            const { org, ref } = await authorize(tx, member);
            const [campuses, announcements, events] = await Promise.all([
                tx.get(ref.collection('campuses')),
                tx.get(ref.collection('announcements').orderBy('createdAt', 'desc')),
                tx.get(ref.collection('audit').orderBy('at', 'desc'))
            ]);
            if (signingIn && !member.setupCompletedAt)
                tx.update(db.collection('adminMemberships').doc(identity.uid), { setupCompletedAt: new Date().toISOString() });
            const organization = {
                id: ref.id,
                name: org.name,
                displayName: org.displayName || org.name,
                type: org.type,
                ...(org.jurisdictionId ? { jurisdictionId: org.jurisdictionId } : {}),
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
                    campuses: campuses.docs.map(doc => {
                        const c = doc.data();
                        return { id: doc.id, name: c.name, city: c.city, levels: c.levels, active: c.active === true, followers: 0 };
                    }),
                    announcements: announcements.docs.map(doc => doc.data().notice),
                    events: events.docs.map(doc => doc.data()),
                    members: [],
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

    async function publish(identity, input) {
        const data = parseAnnouncement(input);
        const fingerprint = createHash('sha256').update(JSON.stringify(data)).digest('hex');
        const id = 'notice_' + createHash('sha256').update(identity.uid + ':' + data.requestId).digest('hex');
        return db.runTransaction(async tx => {
            const member = await membership(tx, identity);
            if (!SCHOOL_ROLES.includes(member?.role))
                throw new RequestError(403, 'Only school administrators can publish a general notice here.');
            const { ref } = await authorize(tx, member);
            const noticeRef = ref.collection('announcements').doc(id);
            const existing = (await tx.get(noticeRef)).data();
            const eventRef = ref.collection('audit').doc(id + '_v1');
            if (existing) {
                if (existing.requestFingerprint !== fingerprint) {
                    throw new RequestError(409, 'This publication request was already used.');
                }
                return { notice: existing.notice, event: (await tx.get(eventRef)).data() };
            }
            const campuses = await tx.getAll(...data.campusIds.map(id => ref.collection('campuses').doc(id)));
            const records = campuses.map(doc => doc.data());
            if (records.some(c => c?.active !== true || !Array.isArray(c.levels)) ||
                data.levels.some(level => !records.some(c => c.levels.includes(level))) ||
                records.some(c => !data.levels.some(level => c.levels.includes(level)))) {
                throw new RequestError(400, 'Choose active campuses that offer the selected education levels.');
            }
            const now = new Date().toISOString();
            const notice = {
                id, orgId: ref.id, title: data.title, type: 'General notice',
                details: data.details, reason: data.reason, otherReason: data.otherReason, sourceUrl: '',
                campusIds: data.campusIds, levels: data.levels, mode: data.mode,
                scope: { kind: 'school', organizationId: ref.id, campusIds: data.campusIds,
                    levelIds: data.levels.map(level => LEVEL_IDS[level]), deliveryMode: data.mode },
                window: 'Custom', effectiveFrom: data.effectiveFrom, effectiveUntil: data.effectiveUntil, publishAt: '',
                createdAt: now, updatedAt: now, publishedAt: now,
                modelVersion: 4, lifecycle: 'published', version: 1,
                revisions: [{ version: 1, at: now, actor: member.name, summary: 'Posted', details: data.details }]
            };
            const event = {
                id: eventRef.id, at: now, actor: member.name, actorUid: identity.uid, action: 'Posted',
                record: data.title, recordId: id, announcementType: notice.type, noticeVersion: 1
            };
            tx.create(noticeRef, { notice, requestFingerprint: fingerprint, createdAt: now });
            tx.create(eventRef, event);
            return { notice, event };
        });
    }

    return async (req, res) => {
        try {
            const path = new URL(req.url, 'http://localhost').pathname;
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
}

module.exports = { createAdminApi };

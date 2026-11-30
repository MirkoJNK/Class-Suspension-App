const { test } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { initializeApp, deleteApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { createAndroidPushWorker, createFcmSender } = require('../android-push-worker.cjs');

test('Android delivery targets scoped devices, resists replay and handles corrections and retries', async t => {
    assert.ok(process.env.FIRESTORE_EMULATOR_HOST, 'Run this integration test with the Firestore emulator.');
    const app = initializeApp({ projectId: 'demo-ready-to-go' }, 'push-worker-test');
    t.after(() => deleteApp(app));
    const db = getFirestore(app);
    const prefix = 'push-' + randomUUID();
    const org = db.collection('organizations').doc(prefix);
    const events = db.collection('pushEvents');
    const devices = db.collection('pushRegistrations');
    const notice = org.collection('announcements').doc('notice');
    let now = Date.now();
    const startAt = now - 10;
    const scopes = {
        main: { kind: 'school', organizationId: org.id, campusIds: ['main'], levelIds: ['college'] },
        north: { kind: 'school', organizationId: org.id, campusIds: ['north'], levelIds: ['college'] }
    };
    const batch = db.batch();
    batch.set(org, { type: 'school', name: 'Test University', accountStatus: 'active', verificationStatus: 'verified' });
    for (const campus of ['main', 'north']) {
        batch.set(org.collection('campuses').doc(campus),
            { active: true, name: campus, levels: ['College', 'Senior High'] });
    }
    const token = name => prefix + ':' + name;
    const device = (name, campusId, levelId = 'college', enabled = true, platform = 'android') => {
        const follow = { schoolId: org.id, campusId, levelId };
        batch.set(devices.doc(prefix + '-' + name), {
            uid: prefix + '-' + name, token: token(name), platform, updatedAt: now,
            categories: { suspensions: enabled, emergencies: false }, follows: [follow, follow]
        });
    };
    device('main', 'main');
    device('north', 'north');
    device('wrong-level', 'main', 'shs');
    device('muted', 'main', 'college', false);
    device('web', 'main', 'college', true, 'web');
    await batch.commit();

    async function publish(version, overrides = {}) {
        const eventRef = events.doc(prefix + '-v' + version);
        await Promise.all([
            notice.set({ notice: { version } }),
            eventRef.set({
                organizationId: org.id, organizationName: 'Test University', announcementId: notice.id,
                announcementType: 'General notice', title: 'Worker test', version, lifecycle: 'published',
                action: 'Posted', category: 'suspensions', currentScope: scopes.main, previousScope: null,
                committedAt: new Date(now).toISOString(), dispatchAt: now, state: 'pending', ...overrides
            })
        ]);
        return eventRef.id;
    }
    const delivery = (event, name) => db.collection('pushDeliveries').doc(event + '_' + prefix + '-' + name);
    const messages = [];
    let failure;
    const worker = createAndroidPushWorker({ db, startAt, now: () => now, random: () => 0,
        levelIds: { College: 'college', 'Senior High': 'shs' },
        send: async message => {
            messages.push(message);
            return failure?.(message) ?? { kind: 'accepted', id: 'test-provider-id' };
        }
    });
    const first = await publish(1);
    await Promise.all([worker(), worker()]);
    await worker();
    assert.deepEqual(messages.map(message => message.token), [token('main')]);
    const accepted = (await delivery(first, 'main').get()).data();
    assert.equal(accepted.state, 'accepted');
    assert.equal(accepted.receipt, 'unknown');
    assert.equal(accepted.attemptCount, 1);

    const update = await publish(2, { action: 'Updated', currentScope: scopes.north, previousScope: scopes.main });
    failure = message => message.token === token('north') ? { kind: 'retry', code: 'fcm-http-429', retryMs: 70_000 } : null;
    messages.length = 0;
    await worker();
    assert.equal(messages.length, 2);
    assert.match(messages.find(message => message.token === token('main')).notification.body, /No longer applies/);
    const retry = (await delivery(update, 'north').get()).data();
    assert.equal(retry.state, 'retry');
    assert.equal(retry.dueAt, now + 70_000);
    now += 69_999;
    await worker();
    assert.equal(messages.length, 2);
    now++;
    failure = undefined;
    await worker();
    assert.equal(messages.length, 3);
    assert.equal((await delivery(update, 'north').get()).get('attemptCount'), 2);

    const beforeCutoff = new Date(startAt - 1).toISOString();
    await publish(3, { committedAt: beforeCutoff, dispatchAt: startAt - 1 });
    messages.length = 0;
    await worker();
    assert.equal(messages.length, 0);
    const superseded = await publish(4);
    const emergency = await publish(5, { announcementType: 'Emergency', category: 'emergencies' });
    failure = message => message.token === token('muted') ? { kind: 'unregistered', code: 'fcm-unregistered' } : null;
    await worker();
    assert.equal((await events.doc(superseded).get()).get('state'), 'superseded');
    assert.deepEqual(messages.map(message => message.token).sort(), [token('main'), token('muted')].sort());
    assert.equal(messages.every(message => message.android.priority === 'HIGH' &&
        message.android.notification.channel_id === 'emergency_alerts'), true);
    assert.equal((await devices.doc(prefix + '-muted').get()).exists, false);
    assert.equal((await delivery(emergency, 'muted').get()).get('state'), 'failed');

    const interrupted = await publish(6);
    const eventRef = events.doc(interrupted);
    await eventRef.update({ dispatchAt: now + 60_000 });
    await delivery(interrupted, 'main').set({
        eventId: interrupted, registrationId: prefix + '-main', uid: prefix + '-main',
        state: 'sending', claimId: 'old-worker', attemptCount: 1, dueAt: now
    });
    messages.length = 0;
    await worker();
    assert.equal(messages.length, 0);
    assert.equal((await delivery(interrupted, 'main').get()).get('state'), 'submissionUnknown');

    const exhausted = await publish(7);
    failure = () => ({ kind: 'retry', code: 'fcm-http-503' });
    for (const advance of [0, 5000, 10000, 20000, 40000]) {
        now += advance;
        await worker();
    }
    assert.equal(messages.length, 4);
    const failureRecord = (await delivery(exhausted, 'main').get()).data();
    assert.equal(failureRecord.attemptCount, 4);
    assert.equal(failureRecord.state, 'failed');
    assert.equal(failureRecord.dueAt, undefined);
});

test('FCM adapter retains Retry-After and distinguishes acceptance, blocked credentials and unknown responses', async () => {
    let reply;
    const sender = createFcmSender({
        projectId: 'demo-ready-to-go', now: () => 0,
        credential: { getAccessToken: async () => ({ access_token: 'test-only' }) },
        fetchRequest: async (url, options) => {
            assert.match(url, /\/projects\/demo-ready-to-go\/messages:send$/);
            assert.equal(options.headers.Authorization, 'Bearer test-only');
            assert.deepEqual(JSON.parse(options.body), { message: { token: 'device' } });
            if (reply instanceof Error) throw reply;
            return reply;
        }
    });
    reply = Response.json({}, { status: 429, headers: { 'Retry-After': '70' } });
    assert.deepEqual(await sender({ token: 'device' }), { kind: 'retry', code: 'fcm-http-429', retryMs: 70_000 });
    reply = Response.json({}, { status: 403 });
    assert.equal((await sender({ token: 'device' })).kind, 'blocked');
    reply = Response.json({ name: 'message-id' });
    assert.deepEqual(await sender({ token: 'device' }), { kind: 'accepted', id: 'message-id' });
    reply = new Error('simulated network timeout');
    assert.equal((await sender({ token: 'device' })).kind, 'unknown');
});

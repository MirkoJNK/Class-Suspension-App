const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createServer } = require('node:http');
const { createHmac, randomUUID } = require('node:crypto');
const { email, password, seed, projectId, orgId, campusId, systemEmail } = require('../scripts/seed-emulators.cjs');
const { createAdminApi } = require('../admin-api.cjs');
const cebu = require('../data/cebu_psgc_2026_09.json');

test('Firebase dashboard access, publication, and system administrator provisioning', async t => {
    assert.deepEqual(cebu, require('../../admin-dashboard/data/cebu_psgc_2026_09.json'));
    const { db, auth, uid } = await seed();
    const sessionSecret = 'integration-test-' + randomUUID();
    const handler = createAdminApi({ projectId, authEmulatorHost: '127.0.0.1:9099', sessionSecret });
    const server = createServer(handler);
    await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
    t.after(() => new Promise(resolve => server.close(resolve)));
    const base = 'http://127.0.0.1:' + server.address().port + '/api/admin/';
    const request = (path, method = 'GET', body, cookie) => {
        const headers = body ? { 'Content-Type': 'application/json', 'X-Ready-To-Go': '1' } : {};
        if (cookie) headers.Cookie = cookie;
        return fetch(base + path, { method, headers, body: body ? JSON.stringify(body) : undefined });
    };
    const draft = {
        type: 'General notice', title: 'Emulator integration ' + randomUUID(),
        details: 'This test stays inside the emulator.',
        campusIds: [campusId], levels: ['College'], mode: 'both', reason: 'Holiday',
        effectiveFrom: '2026-12-01T00:00:00.000Z', effectiveUntil: '2026-12-02T00:00:00.000Z',
        requestId: randomUUID()
    };

    assert.equal((await request('session')).status, 401);
    assert.equal((await request('session', 'POST', { email, password: 'incorrect' })).status, 401);
    assert.equal((await request('announcements', 'POST', draft)).status, 401);

    const outsiderEmail = randomUUID() + '@example.test';
    await auth.createUser({ email: outsiderEmail, password });
    assert.equal((await request('session', 'POST', { email: outsiderEmail, password })).status, 403);

    const response = await request('session', 'POST', { email, password });
    assert.equal(response.status, 200);
    assert.match(response.headers.get('set-cookie'), /HttpOnly; SameSite=Strict/);
    const cookie = response.headers.get('set-cookie').split(';')[0];
    const unsignedCookie = '__session=' + cookie.split('~')[1];
    assert.equal((await request('session', 'GET', undefined, unsignedCookie)).status, 401);
    const workspace = await response.json();
    assert.equal(workspace.organization.id, orgId);
    assert.equal(workspace.session.devOnly, false);
    assert.ok(workspace.store.campuses.some(c => c.id === campusId));

    const registrationUrl = new URL('/v1/student/push-registration', base);
    const signInStudent = async (studentEmail) => {
        const signIn = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key', {
            method: 'POST', headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ email: studentEmail, password, returnSecureToken: true })
        });
        assert.equal(signIn.status, 200, await signIn.clone().text());
        return (await signIn.json()).idToken;
    };
    const student = await auth.getUserByEmail(outsiderEmail);
    const studentToken = await signInStudent(outsiderEmail);
    const device = {
        token: 'emulator-registration-' + randomUUID(), platform: 'web',
        follows: [{ schoolId: orgId, campusId, levelId: 'college' }],
        categories: { suspensions: true, emergencies: false, weather: true, reminders: false }
    };
    const register = (input, token, method = 'PUT') => fetch(registrationUrl, {
        method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: 'Bearer ' + token } : {}) },
        body: JSON.stringify(input)
    });
    assert.equal((await fetch(registrationUrl, { method: 'OPTIONS' })).status, 204);
    assert.equal((await register(device)).status, 401);
    assert.equal((await register({ ...device, follows: [{ ...device.follows[0], campusId: 'absent' }] }, studentToken)).status, 404);
    assert.equal((await register({ ...device, uid: 'untrusted-user', follows: [...device.follows, ...device.follows] }, studentToken)).status, 200);
    const registered = await db.collection('pushRegistrations').where('uid', '==', student.uid).get();
    assert.equal(registered.size, 1);
    assert.deepEqual(registered.docs[0].get('follows'), device.follows);
    assert.deepEqual(registered.docs[0].get('categories'), device.categories);
    const anotherToken = await signInStudent(email);
    assert.equal((await register(device, anotherToken)).status, 409);
    assert.equal((await register({ token: device.token }, anotherToken, 'DELETE')).status, 200);
    assert.equal((await registered.docs[0].ref.get()).exists, true);
    assert.equal((await register({ token: device.token }, studentToken, 'DELETE')).status, 200);
    assert.equal((await registered.docs[0].ref.get()).exists, false);

    const loadPushEvents = async (noticeId) => {
        const events = await db.collection('pushEvents').where('announcementId', '==', noticeId).get();
        return events.docs.map(doc => doc.data()).sort((a, b) => a.version - b.version);
    };
    assert.equal((await request('announcements', 'POST', { ...draft, campusIds: ['outside-school'] }, cookie)).status, 400);
    assert.equal((await request('announcements', 'POST', { ...draft, type: 'Class suspension' }, cookie)).status, 400);
    assert.equal((await request('announcements', 'POST', { ...draft, reason: 'Other' }, cookie)).status, 400);
    assert.equal((await request('announcements', 'POST', { ...draft, mode: 'hybrid' }, cookie)).status, 400);
    const invalidPeriod = await request('announcements', 'POST', { ...draft, effectiveUntil: draft.effectiveFrom }, cookie);
    assert.equal(invalidPeriod.status, 400);
    assert.equal((await invalidPeriod.json()).error, 'End time must be after start time.');
    assert.equal((await fetch(base + 'announcements', {
        method: 'POST', headers: { 'Content-Type': 'application/json', Cookie: cookie }, body: JSON.stringify(draft)
    })).status, 403);

    const [published, retried] = await Promise.all([
        request('announcements', 'POST', draft, cookie),
        request('announcements', 'POST', draft, cookie)
    ]);
    assert.equal(published.status, 201, await published.clone().text());
    assert.equal(retried.status, 201, await retried.clone().text());
    const first = await published.json();
    assert.deepEqual(await retried.json(), first);
    assert.equal(first.notice.reason, 'Holiday');
    assert.equal(first.notice.effectiveFrom, draft.effectiveFrom);
    assert.deepEqual(first.notice.scope.levelIds, ['college']);
    assert.equal(first.notice.scope.deliveryMode, 'both');
    assert.equal((await request('announcements', 'POST', { ...draft, title: 'Changed retry' }, cookie)).status, 409);
    const org = db.collection('organizations').doc(orgId);
    assert.equal((await org.collection('announcements').doc(first.notice.id).get()).data().notice.title, draft.title);
    assert.equal((await org.collection('audit').doc(first.event.id).get()).data().actorUid, uid);
    assert.equal(first.notice.publishedAt, first.event.at);
    const publishEvents = await loadPushEvents(first.notice.id);
    assert.equal(publishEvents.length, 1);
    assert.equal(publishEvents[0].action, 'Posted');
    assert.deepEqual(publishEvents[0].currentScope, first.notice.scope);
    assert.equal(publishEvents[0].committedAt, first.event.at);
    const restored = await (await request('session', 'GET', undefined, cookie)).json();
    assert.ok(restored.store.announcements.some(n => n.id === first.notice.id));

    const publicRead = path => fetch(new URL(path, base));
    const campusInput = { name: `Cebu campus ${randomUUID()}`, jurisdictionId: cebu.locations[0].id, levels: ['College'] };
    assert.equal((await request('campuses', 'POST', campusInput)).status, 401);
    const createdCampus = await request('campuses', 'POST', campusInput, cookie);
    assert.equal(createdCampus.status, 201, await createdCampus.clone().text());
    const { campus, event: campusEvent } = await createdCampus.json();
    assert.equal(campus.jurisdictionId, campusInput.jurisdictionId);
    assert.equal(campusEvent.actorUid, uid);
    assert.equal((await request('campuses', 'POST', campusInput, cookie)).status, 409);
    const campusPath = `campuses/${campus.id}`;
    const updatedCampus = await request(campusPath, 'PATCH', { ...campusInput, name: `${campus.name} Main` }, cookie);
    assert.equal(updatedCampus.status, 200);
    const directory = await (await publicRead('/v1/schools')).json();
    assert.deepEqual(directory.schools.find(s => s.id === orgId).campuses.find(c => c.id === campus.id).levels, ['college']);
    const query = `?schoolId=${orgId}&campusId=${campus.id}&levelId=college`;
    const status = await (await publicRead('/v1/student/status' + query)).json();
    assert.equal(status.resolverApproved, true);
    assert.ok(['waiting', 'ongoing'].includes(status.state));
    const testNotice = { ...draft, requestId: randomUUID(), campusIds: [campus.id],
        effectiveFrom: new Date(Date.now() - 60000).toISOString(), effectiveUntil: new Date(Date.now() + 3600000).toISOString() };
    const draftNotice = await request('announcements', 'POST', { ...testNotice,
        title: '', details: '', effectiveFrom: '', effectiveUntil: '', campusIds: [], levels: [], draft: true }, cookie);
    assert.equal(draftNotice.status, 201, await draftNotice.clone().text());
    const savedDraft = (await draftNotice.json()).notice;
    assert.deepEqual(await loadPushEvents(savedDraft.id), []);
    const unpublishedFeed = await (await publicRead('/v1/student/announcements' + query)).json();
    assert.ok(!unpublishedFeed.items.some(notice => notice.id === savedDraft.id));
    const createdNotice = await request(`announcements/${savedDraft.id}`, 'PATCH', { ...testNotice, version: 1 }, cookie);
    assert.equal(createdNotice.status, 200, await createdNotice.clone().text());
    const { notice: scopedNotice } = await createdNotice.json();
    const feed = await (await publicRead('/v1/student/announcements' + query)).json();
    assert.equal(feed.officialScopeResolved, true);
    assert.equal(feed.items.find(n => n.id === scopedNotice.id).announcementType, 'general_notice');
    const noticePath = `announcements/${scopedNotice.id}`;
    const edit = { ...testNotice, requestId: randomUUID(), title: 'Updated scoped announcement', mode: 'online', version: 2 };
    const edited = await request(noticePath, 'PATCH', edit, cookie);
    assert.equal(edited.status, 200, await edited.clone().text());
    const editedData = await edited.json();
    assert.equal(editedData.notice.publishedAt, scopedNotice.publishedAt);
    assert.equal(editedData.event.noticeVersion, 3);
    assert.deepEqual(await (await request(noticePath, 'PATCH', edit, cookie)).json(), editedData);
    assert.equal((await request(noticePath, 'DELETE', { version: 2 }, cookie)).status, 409);
    assert.equal((await request(noticePath, 'DELETE', { version: 3 }, cookie)).status, 200);
    const history = await (await publicRead('/v1/student/announcements' + query)).json();
    assert.equal(history.items.find(n => n.id === scopedNotice.id).retracted, true);
    const noticeEvents = await loadPushEvents(scopedNotice.id);
    assert.deepEqual(noticeEvents.map(event => event.action), ['Posted', 'Updated', 'Cancelled']);
    assert.deepEqual(noticeEvents[1].previousScope, scopedNotice.scope);
    assert.deepEqual(noticeEvents[1].currentScope, editedData.notice.scope);
    assert.notDeepEqual(noticeEvents[1].currentScope, noticeEvents[1].previousScope);
    assert.deepEqual(noticeEvents[2].previousScope, editedData.notice.scope);
    assert.equal(noticeEvents[2].currentScope, null);
    const dueTime = Date.now() + 2200;
    const scheduledResponse = await request('announcements', 'POST', {
        ...testNotice, requestId: randomUUID(), publishAt: new Date(dueTime).toISOString()
    }, cookie);
    assert.equal(scheduledResponse.status, 201, await scheduledResponse.clone().text());
    const { notice: scheduled } = await scheduledResponse.json();
    assert.equal(scheduled.lifecycle, 'scheduled');
    assert.deepEqual(await loadPushEvents(scheduled.id), []);
    await handler.processDuePublications();
    assert.equal((await org.collection('announcements').doc(scheduled.id).get()).get('notice.lifecycle'), 'scheduled');
    await new Promise(resolve => setTimeout(resolve, Math.max(0, dueTime - Date.now() + 5)));
    await Promise.all([handler.processDuePublications(), handler.processDuePublications()]);
    const publishedAfterSchedule = (await org.collection('announcements').doc(scheduled.id).get()).get('notice');
    assert.deepEqual((await loadPushEvents(scheduled.id)).map(event => event.action), ['Posted']);
    assert.equal(publishedAfterSchedule.lifecycle, 'published');
    assert.ok(Date.parse(publishedAfterSchedule.publishedAt) >= dueTime);
    assert.equal(publishedAfterSchedule.version, 2);
    const scheduledForCancellationResponse = await request('announcements', 'POST', {
        ...testNotice, requestId: randomUUID(), publishAt: new Date(Date.now() + 60000).toISOString()
    }, cookie);
    assert.equal(scheduledForCancellationResponse.status, 201);
    const { notice: scheduledForCancellation } = await scheduledForCancellationResponse.json();
    assert.equal((await request(`announcements/${scheduledForCancellation.id}`, 'DELETE', { version: 1 }, cookie)).status, 200);
    assert.equal((await db.collection('scheduledAnnouncements').doc(scheduledForCancellation.id).get()).exists, false);
    assert.deepEqual(await loadPushEvents(scheduledForCancellation.id), []);
    const emergencyPost = await request('announcements', 'POST', {
        ...testNotice, type: 'Emergency', mode: 'All', requestId: randomUUID(), effectiveFrom: '', effectiveUntil: ''
    }, cookie);
    assert.equal(emergencyPost.status, 201, await emergencyPost.clone().text());
    const { notice: emergency } = await emergencyPost.json();
    const emergencyPath = `announcements/${emergency.id}`;
    assert.equal((await request(emergencyPath, 'DELETE', { version: 1 }, cookie)).status, 200);
    assert.equal((await request(emergencyPath, 'DELETE', { version: 1 }, cookie)).status, 200);
    assert.deepEqual((await loadPushEvents(emergency.id)).map(event => [event.category, event.lifecycle]),
        [['emergencies', 'published'], ['emergencies', 'resolved']]);
    const partialInput = { ...testNotice, type: 'Partial class suspension', mode: 'All', requestId: randomUUID() };
    const partialPost = await request('announcements', 'POST', partialInput, cookie);
    assert.equal(partialPost.status, 201, await partialPost.clone().text());
    const { notice: partial } = await partialPost.json();
    const partialStatus = await (await publicRead('/v1/student/status' + query)).json();
    assert.equal(partialStatus.state, 'partial');
    assert.equal(partialStatus.announcementId, partial.id);
    assert.equal((await request('announcements', 'POST', { ...partialInput, requestId: randomUUID() }, cookie)).status, 409);
    assert.equal((await request(campusPath, 'DELETE', {}, cookie)).status, 409);
    const resumed = await request('announcements', 'POST', { ...partialInput, type: 'Resumption', requestId: randomUUID(),
        reason: '', effectiveFrom: '', effectiveUntil: '', neutralResumption: true }, cookie);
    assert.equal(resumed.status, 201, await resumed.clone().text());
    const resumeStatus = await (await publicRead('/v1/student/status' + query)).json();
    assert.equal(resumeStatus.state, 'ongoing');
    assert.equal((await request(`announcements/${partial.id}`, 'DELETE', { version: 1 }, cookie)).status, 200);
    assert.equal((await request(campusPath, 'DELETE', {}, cookie)).status, 200);
    assert.equal((await org.collection('campuses').doc(campus.id).get()).data().active, false);
    assert.equal((await publicRead('/v1/student/status' + query)).status, 404);

    const outsiderRead = await fetch('http://127.0.0.1:8080/v1/projects/' + projectId +
        '/databases/(default)/documents/organizations/' + orgId + '/announcements/' + first.notice.id);
    assert.equal(outsiderRead.status, 403);
    const membership = db.collection('adminMemberships').doc(uid);
    await membership.update({ status: 'Revoked' });
    try {
        assert.equal((await request('session', 'GET', undefined, cookie)).status, 403);
        assert.equal((await request('announcements', 'POST', { ...draft, requestId: randomUUID() }, cookie)).status, 403);
    } finally {
        await membership.update({ status: 'Active' });
    }
    await org.update({ accountStatus: 'suspended', suspensionReason: 'Demo verification review.' });
    try {
        const suspended = await request('session', 'GET', undefined, cookie);
        assert.equal(suspended.status, 403);
        assert.match((await suspended.json()).error, /Demo verification review/);
        assert.equal((await request('announcements', 'POST', { ...draft, requestId: randomUUID() }, cookie)).status, 403);
    } finally {
        await org.update({ accountStatus: 'active' });
    }
    const signOut = await request('session', 'DELETE', {}, cookie);
    assert.equal(signOut.status, 200);
    assert.match(signOut.headers.get('set-cookie'), /Max-Age=0/);

    const lockedEmail = randomUUID() + '@example.test';
    const unknownEmail = randomUUID() + '@example.test';
    const lockedUser = await auth.createUser({ email: lockedEmail, password });
    await db.collection('adminMemberships').doc(lockedUser.uid).set({
        orgId, name: 'Lockout test', role: 'organization_admin', status: 'Active'
    });
    for (let attempt = 1; attempt <= 5; attempt++) {
        const [known, unknown] = await Promise.all([lockedEmail, unknownEmail].map(target =>
            request('session', 'POST', { email: target, password: 'incorrect' })));
        assert.equal(known.status, attempt < 5 ? 401 : 429);
        assert.equal(unknown.status, known.status);
        assert.deepEqual(await unknown.json(), await known.json());
    }
    assert.equal((await request('session', 'POST', { email: lockedEmail.toUpperCase(), password })).status, 429);
    const attemptsId = createHmac('sha256', sessionSecret).update('login:' + lockedEmail).digest('hex');
    const attempts = db.collection('adminSignInAttempts').doc(attemptsId);
    const lock = (await attempts.get()).data();
    assert.equal(lock.failures, 5);
    assert.ok(lock.lockedUntil > Date.now() + 14 * 60 * 1000);
    assert.ok(lock.lockedUntil <= Date.now() + 15 * 60 * 1000);
    await attempts.update({ lockedUntil: Date.now() - 1 });
    assert.equal((await request('session', 'POST', { email: lockedEmail, password })).status, 200);

    const systemResponse = await request('session', 'POST', { email: systemEmail, password });
    assert.equal(systemResponse.status, 200);
    const systemCookie = systemResponse.headers.get('set-cookie').split(';')[0];
    const systemWorkspace = await systemResponse.json();
    assert.equal(systemWorkspace.session.role, 'system_admin');
    assert.ok(systemWorkspace.platform.organizations.some(school => school.id === orgId));
    assert.equal((await request('announcements', 'POST', draft, systemCookie)).status, 403);

    const schoolKey = randomUUID();
    const provision = {
        name: 'Test School ' + schoolKey, displayName: schoolKey, schoolSector: 'private',
        ownerName: 'Provisioned Admin', email: schoolKey + '@example.test'
    };
    const endpoint = 'system/school-admins';
    assert.equal((await request(endpoint, 'POST', provision)).status, 401);
    assert.equal((await request(endpoint, 'POST', provision, cookie)).status, 403);
    assert.equal((await request(endpoint, 'POST', { ...provision, type: 'invalid' }, systemCookie)).status, 400);
    assert.equal((await request(endpoint, 'POST', { ...provision, role: 'system_admin' }, systemCookie)).status, 400);
    const provisioning = await request(endpoint, 'POST', provision, systemCookie);
    assert.equal(provisioning.status, 201, await provisioning.clone().text());
    const provisioned = await provisioning.json();
    assert.ok(provisioned.setupLink, 'A new account must have a setup link');
    const setupUrl = new URL(provisioned.setupLink);
    assert.ok(setupUrl.searchParams.get('oobCode'));
    const retry = await (await request(endpoint, 'POST', provision, systemCookie)).json();
    assert.equal(retry.orgId, provisioned.orgId);
    assert.equal((await request(endpoint, 'POST', { ...provision, email: randomUUID() + '@example.test' }, systemCookie)).status, 409);

    const newPassword = 'Emulator-setup-' + randomUUID();
    const completedSetup = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:resetPassword?key=demo-api-key', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ oobCode: setupUrl.searchParams.get('oobCode'), newPassword })
    });
    assert.equal(completedSetup.status, 200);
    assert.equal((await request('session', 'POST', { email: provision.email, password: newPassword })).status, 403);
    const schoolEndpoint = 'system/schools/' + provisioned.orgId;
    assert.equal((await request(schoolEndpoint, 'PATCH', { status: 'verified' }, systemCookie)).status, 200);
    const schoolResponse = await request('session', 'POST', { email: provision.email, password: newPassword });
    assert.equal(schoolResponse.status, 200);
    const schoolCookie = schoolResponse.headers.get('set-cookie').split(';')[0];
    const schoolWorkspace = await schoolResponse.json();
    assert.equal(schoolWorkspace.session.role, 'organization_owner');
    const coAdminEmail = `co-admin-${randomUUID()}@example.test`;
    const coAdminInvite = { email: coAdminEmail, role: 'Admin' };
    assert.equal((await request('co-admins', 'POST', coAdminInvite)).status, 401);
    assert.equal((await request('co-admins', 'POST', coAdminInvite, systemCookie)).status, 403);
    assert.equal((await request('co-admins', 'POST', { ...coAdminInvite, role: 'Owner' }, schoolCookie)).status, 400);
    assert.equal((await request('co-admins', 'POST', { ...coAdminInvite, orgId }, schoolCookie)).status, 400);
    const invitation = await request('co-admins', 'POST', coAdminInvite, schoolCookie);
    assert.equal(invitation.status, 201, await invitation.clone().text());
    assert.equal((await invitation.json()).delivery, 'sent');
    const team = (await (await request('session', 'GET', undefined, schoolCookie)).json()).store.members;
    const inviteMember = team.find(member => member.email === coAdminEmail);
    assert.equal(inviteMember.status, 'Invited');
    assert.equal(inviteMember.role, 'Admin');
    assert.equal((await request('co-admins/' + inviteMember.id, 'DELETE', {}, cookie)).status, 404);
    assert.equal((await request('co-admins/' + inviteMember.id + '/resend', 'POST', {}, cookie)).status, 404);
    assert.equal((await request('system/members/' + inviteMember.id, 'PATCH', { status: 'Active' }, systemCookie)).status, 409);
    const repeatInvite = await request('co-admins', 'POST', coAdminInvite, schoolCookie);
    assert.equal((await repeatInvite.json()).delivery, 'pending');
    const alternateEmail = `cancel-invite-${randomUUID()}@example.test`;
    assert.equal((await request('co-admins', 'POST', { email: alternateEmail, role: 'Admin' }, schoolCookie)).status, 201);
    const pendingTeam = (await (await request('session', 'GET', undefined, schoolCookie)).json()).store.members;
    const pendingId = pendingTeam.find(member => member.email === alternateEmail).id;
    assert.equal((await request('co-admins/' + pendingId, 'DELETE', {}, schoolCookie)).status, 200);
    assert.equal((await request('co-admins/' + pendingId + '/resend', 'POST', {}, schoolCookie)).status, 404);
    assert.equal((await db.collection('adminMemberships').doc(pendingId).get()).get('status'), 'Revoked');
    const emulatorCodes = await fetch(`http://127.0.0.1:9099/emulator/v1/projects/${projectId}/oobCodes`);
    const setup = (await emulatorCodes.json()).oobCodes.filter(item => item.email === coAdminEmail);
    assert.equal(setup.length, 1);
    await db.collection('adminMemberships').doc(inviteMember.id).update({ inviteSendAt: Date.now() - 120000 });
    const resent = await request('co-admins/' + inviteMember.id + '/resend', 'POST', {}, schoolCookie);
    assert.equal(resent.status, 200);
    assert.equal((await resent.json()).delivery, 'sent');
    const codesAfterResend = await fetch(`http://127.0.0.1:9099/emulator/v1/projects/${projectId}/oobCodes`);
    const resentCode = (await codesAfterResend.json()).oobCodes.find(item =>
        item.email === coAdminEmail && item.oobCode !== setup[0].oobCode);
    assert.ok(resentCode, 'Resend must create a fresh Firebase setup link');
    const activatedPassword = 'Setup-link-' + randomUUID();
    const setPassword = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:resetPassword?key=demo-api-key', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ oobCode: resentCode.oobCode, newPassword: activatedPassword })
    });
    assert.equal(setPassword.status, 200);
    const coAdminLogin = await request('session', 'POST', { email: coAdminEmail, password: activatedPassword });
    assert.equal(coAdminLogin.status, 200, await coAdminLogin.clone().text());
    const coAdminWorkspace = await coAdminLogin.json();
    assert.equal(coAdminWorkspace.session.role, 'organization_admin');
    assert.equal(coAdminWorkspace.session.orgId, provisioned.orgId);
    assert.equal(coAdminWorkspace.store.members.find(member => member.id === inviteMember.id).status, 'Active');
    const coAdminCookie = coAdminLogin.headers.get('set-cookie').split(';')[0];
    assert.equal((await request('co-admins/' + schoolWorkspace.session.uid, 'DELETE', {}, coAdminCookie)).status, 404);
    assert.equal((await request('co-admins/' + inviteMember.id, 'DELETE', {}, schoolCookie)).status, 200);
    assert.equal((await request('session', 'GET', undefined, coAdminCookie)).status, 403);
    assert.equal((await request('session', 'POST', { email: coAdminEmail, password: activatedPassword })).status, 403);
    assert.equal(schoolWorkspace.organization.id, provisioned.orgId);
    assert.equal(schoolWorkspace.store.announcements.length, 0);
    const repeat = await (await request(endpoint, 'POST', provision, systemCookie)).json();
    assert.equal(repeat.setupLink, null);

    const existing = { schoolId: provisioned.orgId, email: randomUUID() + '@example.test', ownerName: 'Additional Admin' };
    assert.equal((await request(endpoint, 'POST', existing, systemCookie)).status, 201);
    const systemUpdated = await (await request('session', 'GET', undefined, systemCookie)).json();
    assert.ok(systemUpdated.platform.access.some(m => m.email === existing.email && m.role === 'organization_admin'));
    assert.equal(systemUpdated.platform.events.filter(e => e.action === 'Provisioned school administrator' && e.record === provision.email).length, 1);

    const memberEndpoint = 'system/members/' + schoolWorkspace.session.uid;
    assert.equal((await request(memberEndpoint, 'PATCH', { status: 'Revoked' }, systemCookie)).status, 200);
    assert.equal((await request('session', 'GET', undefined, schoolCookie)).status, 403);
    assert.equal((await request(memberEndpoint, 'PATCH', { status: 'Active' }, systemCookie)).status, 200);
    assert.equal((await request('session', 'GET', undefined, schoolCookie)).status, 200);
    assert.equal((await request(schoolEndpoint, 'PATCH', { status: 'suspended' }, systemCookie)).status, 400);
    assert.equal((await request(schoolEndpoint, 'PATCH', { status: 'suspended', reason: 'Verification review in progress.' }, systemCookie)).status, 200);
    const blocked = await request('session', 'GET', undefined, schoolCookie);
    assert.equal(blocked.status, 403);
    assert.match((await blocked.json()).error, /Verification review in progress/);
    assert.equal((await request(schoolEndpoint, 'PATCH', { status: 'pending' }, systemCookie)).status, 200);
    assert.equal((await request('session', 'GET', undefined, schoolCookie)).status, 200);

    const allLgus = await db.collection('organizations').where('type', '==', 'lgu').get();
    const used = new Set(allLgus.docs.map(doc => doc.data().jurisdictionId));
    const location = cebu.locations.find(place => !used.has(place.id) && place.kind === 'municipality');
    assert.ok(location, 'An unused municipality is required for this emulator test.');
    const lguKey = randomUUID();
    const lguDraft = { type: 'lgu', name: 'Test LGU ' + lguKey, displayName: lguKey,
        ownerName: 'LGU Test Administrator', email: lguKey + '@example.test' };
    const lguPath = 'system/organization-admins';
    assert.equal((await request(lguPath, 'POST', lguDraft, systemCookie)).status, 400);
    assert.equal((await request(lguPath, 'POST', { ...lguDraft, jurisdictionId: '0000000000' }, systemCookie)).status, 400);
    const lguResponse = await request(lguPath, 'POST', { ...lguDraft, jurisdictionId: location.id }, systemCookie);
    assert.equal(lguResponse.status, 201, await lguResponse.clone().text());
    const lgu = await lguResponse.json();
    const lguDoc = (await db.collection('organizations').doc(lgu.orgId).get()).data();
    assert.equal(lguDoc.type, 'lgu');
    assert.equal(lguDoc.jurisdictionId, location.id);
    assert.equal(lguDoc.verificationStatus, 'pending');
    assert.equal((await request(lguPath, 'POST', { ...lguDraft, name: 'Duplicate jurisdiction ' + lguKey,
        email: randomUUID() + '@example.test', jurisdictionId: location.id }, systemCookie)).status, 409);
    const lguReset = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:resetPassword?key=demo-api-key', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ oobCode: new URL(lgu.setupLink).searchParams.get('oobCode'), newPassword })
    });
    assert.equal(lguReset.status, 200);
    assert.equal((await request('session', 'POST', { email: lguDraft.email, password: newPassword })).status, 403);
    assert.equal((await request('system/organizations/' + lgu.orgId, 'PATCH', { status: 'verified' }, systemCookie)).status, 200);
    const lguLogin = await request('session', 'POST', { email: lguDraft.email, password: newPassword });
    assert.equal(lguLogin.status, 200);
    const lguWorkspace = await lguLogin.json();
    assert.equal(lguWorkspace.session.role, 'lgu_admin');
    assert.equal(lguWorkspace.organization.jurisdictionId, location.id);
    const lguCookie = lguLogin.headers.get('set-cookie').split(';')[0];
    assert.equal((await request('announcements', 'POST', draft, lguCookie)).status, 403);
    const lguNotice = { ...draft, campusIds: [], schoolSectors: ['public'], jurisdictionId: location.id, requestId: randomUUID() };
    const lguPublished = await request('announcements', 'POST', lguNotice, lguCookie);
    assert.equal(lguPublished.status, 201, await lguPublished.clone().text());
    const lguScope = (await lguPublished.json()).notice.scope;
    assert.equal(lguScope.jurisdictionId, location.id);
    assert.deepEqual(lguScope.schoolSectors, ['public']);
    assert.equal((await request(lguPath, 'POST', lguDraft, lguCookie)).status, 403);
});

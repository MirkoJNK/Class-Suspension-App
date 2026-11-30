const { createHash, randomBytes, randomUUID } = require('node:crypto');

const resendDelayMs = 60_000;

function createCoAdmins({ db, auth, RequestError, membership, authorize, authEmulatorHost, webApiKey }) {
    const members = db.collection('adminMemberships');
    const invitations = db.collection('coAdminInvitations');

    async function scope(tx, identity) {
        const member = await membership(tx, identity);
        return authorize(tx, member);
    }

    function audit(tx, ref, identity, member, action, id, email) {
        const event = ref.collection('audit').doc();
        tx.create(event, { id: event.id, at: new Date().toISOString(), actor: member.name,
            actorUid: identity.uid, action, record: email, recordId: id });
    }

    async function list(tx, orgId, actorUid) {
        const snapshot = await tx.get(members.where('orgId', '==', orgId));
        return snapshot.docs.flatMap(doc => {
            const member = doc.data();
            if (!['Active', 'Invited'].includes(member.status)) return [];
            const owner = member.role === 'organization_owner' || member.role === 'lgu_admin' && !member.invitedCoAdmin;
            return [{ id: doc.id, name: member.name, email: member.email || '', role: owner ? 'Owner' : 'Admin',
                status: member.status, invitedAt: member.invitedAt || '',
                manageable: member.invitedCoAdmin === true && doc.id !== actorUid }];
        });
    }

    function deliveryEndpoint() {
        const base = authEmulatorHost ? `http://${authEmulatorHost}/identitytoolkit.googleapis.com` : 'https://identitytoolkit.googleapis.com';
        const key = authEmulatorHost ? 'demo-api-key' : webApiKey;
        if (!key) throw new RequestError(503, 'Invitation email is unavailable.');
        const url = new URL(base + '/v1/accounts:sendOobCode');
        url.searchParams.set('key', key);
        return url;
    }

    async function send(identity, id, firstAttempt) {
        const endpoint = deliveryEndpoint();
        const email = await db.runTransaction(async tx => {
            const { ref, member } = await scope(tx, identity);
            const targetRef = members.doc(id);
            const target = (await tx.get(targetRef)).data();
            if (target?.orgId !== ref.id || !target.invitedCoAdmin || target.status !== 'Invited') {
                throw new RequestError(404, 'That pending invitation is unavailable.');
            }
            const now = Date.now();
            if (target.inviteSendAt && (firstAttempt || target.inviteSendAt + resendDelayMs > now)) {
                return null;
            }
            tx.update(targetRef, { inviteSendAt: now });
            if (!firstAttempt) audit(tx, ref, identity, member, 'Requested invitation resend', id, target.email);
            return target.email;
        });
        if (!email) return { delivery: 'pending' };
        try {
            const response = await fetch(endpoint, { method: 'POST', headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({ requestType: 'PASSWORD_RESET', email }), signal: AbortSignal.timeout(10000) });
            return { delivery: response.ok ? 'sent' : 'unconfirmed' };
        } catch {
            return { delivery: 'unconfirmed' };
        }
    }

    async function invite(identity, input) {
        deliveryEndpoint();
        const email = typeof input.email === 'string' ? input.email.trim().toLowerCase() : '';
        if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
            Object.keys(input).some(field => field !== 'email' && field !== 'role') || input.role !== 'Admin') {
            throw new RequestError(400, 'Enter a valid email and select the Admin role.');
        }
        const invitationRef = invitations.doc(createHash('sha256').update(email).digest('hex'));
        const job = await db.runTransaction(async tx => {
            const { ref } = await scope(tx, identity);
            const existing = (await tx.get(invitationRef)).data();
            if (existing) {
                if (existing.orgId !== ref.id) throw new RequestError(409, 'This email cannot be invited.');
                return existing;
            }
            const data = { uid: `co_admin_${randomUUID()}`, orgId: ref.id };
            tx.create(invitationRef, data);
            return data;
        });
        let user;
        try {
            user = await auth.createUser({ uid: job.uid, email, password: randomBytes(32).toString('base64url') });
        } catch (error) {
            if (!['auth/uid-already-exists', 'auth/email-already-exists'].includes(error.code)) throw error;
            user = await auth.getUser(job.uid).catch(cause => {
                if (cause.code !== 'auth/user-not-found') throw cause;
                return null;
            });
        }
        if (user?.email !== email) {
            await db.runTransaction(async tx => {
                const [reserved, target] = await tx.getAll(invitationRef, members.doc(job.uid));
                if (reserved.get('uid') === job.uid && !target.exists) tx.delete(invitationRef);
            });
            throw new RequestError(409, 'This email already belongs to a Firebase account.');
        }
        await db.runTransaction(async tx => {
            const { org, ref, member } = await scope(tx, identity);
            if (ref.id !== job.orgId) throw new RequestError(409, 'The administrator workspace changed. Try again.');
            const target = members.doc(job.uid);
            const [reservation, current] = await tx.getAll(invitationRef, target);
            if (reservation.get('uid') !== job.uid) throw new RequestError(409, 'The invitation changed. Try again.');
            if (current.exists) {
                if (current.get('status') === 'Invited') return;
                throw new RequestError(409, 'This account already has an access record.');
            }
            tx.create(target, { orgId: ref.id, email, name: email, role: org.type === 'lgu' ? 'lgu_admin' : 'organization_admin',
                status: 'Invited', invitedCoAdmin: true, invitedAt: new Date().toISOString() });
            audit(tx, ref, identity, member, 'Invited co-admin', job.uid, email);
        });
        return send(identity, job.uid, true);
    }

    async function revoke(identity, id) {
        return db.runTransaction(async tx => {
            const { ref, member } = await scope(tx, identity);
            const target = members.doc(id);
            const invitation = (await tx.get(target)).data();
            if (id === identity.uid || invitation?.orgId !== ref.id || !invitation.invitedCoAdmin) {
                throw new RequestError(404, 'That co-admin is unavailable for this action.');
            }
            if (invitation.status === 'Revoked') return {};
            tx.update(target, { status: 'Revoked' });
            audit(tx, ref, identity, member, invitation.status === 'Invited' ? 'Cancelled invitation' : 'Removed co-admin', id, invitation.email);
            return {};
        });
    }

    function acceptance(identity, member, signingIn) {
        return signingIn && member?.status === 'Invited' && member.invitedCoAdmin === true &&
            identity.email === member.email && identity.firebase?.sign_in_provider === 'password' &&
            ['organization_admin', 'lgu_admin'].includes(member.role);
    }

    return { list, invite, resend: (identity, id) => send(identity, id, false), revoke, acceptance, audit };
}

module.exports = { createCoAdmins };

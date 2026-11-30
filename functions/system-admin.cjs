const { createHash, randomBytes, randomUUID } = require('node:crypto');
const { locations } = require('./data/cebu_psgc_2026_09.json');

const organizationTypes = ['school', 'lgu'];
const organizationRoles = ['organization_owner', 'organization_admin', 'lgu_admin'];
const jurisdictionIds = new Set(locations.map(location => location.id));
const key = value => createHash('sha256').update(value.toLowerCase()).digest('hex');
const normalize = value => typeof value === 'string' ? value.trim().replace(/\s+/g, ' ') : '';
const validId = value => typeof value === 'string' && /^[a-zA-Z0-9_-]{1,128}$/.test(value);

function createSystemAdmin({ db, auth, RequestError }) {
    const members = db.collection('adminMemberships');
    const organizationsRef = db.collection('organizations');
    const audit = db.collection('platformAudit');

    async function authorize(tx, identity) {
        const member = (await tx.get(members.doc(identity.uid))).data();
        if (member?.role !== 'system_admin' || member.status !== 'Active') {
            throw new RequestError(403, 'System administrator access is required.');
        }
        return member;
    }

    function auditEvent(tx, identity, admin, action, targetId, record) {
        const ref = audit.doc();
        tx.create(ref, { id: ref.id, actor: admin.name, actorUid: identity.uid, at: new Date().toISOString(), action, targetId, record });
    }

    async function workspace(tx, identity, member) {
        const [organizations, access, events] = await Promise.all([
            tx.get(organizationsRef.where('type', 'in', organizationTypes)),
            tx.get(members.where('role', 'in', organizationRoles)),
            tx.get(audit.orderBy('at', 'desc').limit(100))
        ]);
        return {
            session: { uid: identity.uid, displayName: member.name, email: identity.email || '', role: 'system_admin', devOnly: false },
            platform: {
                version: 2,
                organizations: organizations.docs.map(doc => {
                    const org = doc.data();
                    const verified = org.verificationStatus === 'verified';
                    const suspended = org.accountStatus === 'suspended';
                    return {
                        id: doc.id, name: org.name, displayName: org.displayName || org.name,
                        type: org.type, ...(org.schoolSector ? { schoolSector: org.schoolSector } : {}),
                        ...(org.jurisdictionId ? { jurisdictionId: org.jurisdictionId } : {}),
                        verified, status: suspended ? 'suspended' : verified ? 'verified' : 'pending',
                        accountStatus: org.accountStatus, verificationStatus: org.verificationStatus,
                        contactEmail: org.contactEmail || '', ownerName: org.ownerName || '', createdAt: org.createdAt || ''
                    };
                }),
                access: access.docs.map(doc => {
                    const m = doc.data();
                    return { id: doc.id, orgId: m.orgId, name: m.name, email: m.email || '', role: m.role, status: m.status };
                }),
                events: events.docs.map(doc => doc.data())
            }
        };
    }

    function parseProvision(input) {
        if ((input.type !== undefined && !organizationTypes.includes(input.type)) || input.role !== undefined)
            throw new RequestError(400, 'Choose School / University or LGU. The server assigns the administrator role.');
        const ownerName = normalize(input.ownerName);
        const email = typeof input.email === 'string' ? input.email.trim().toLowerCase() : '';
        if (!ownerName || ownerName.length > 120 || email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
            throw new RequestError(400, 'Enter the administrator’s name and a valid email.');
        }
        const existingId = input.organizationId ?? input.schoolId;
        if (existingId !== undefined) {
            if (!validId(existingId)) throw new RequestError(400, 'Choose an organization.');
            // Preserve the request fingerprint for school accounts created before LGU support.
            return { schoolId: existingId, ownerName, email };
        }
        const name = normalize(input.name);
        const displayName = normalize(input.displayName);
        if (!name || name.length > 200 || !displayName || displayName.length > 40)
            throw new RequestError(400, 'Enter an organization name and a short name up to 40 characters.');
        if (input.type === 'lgu') {
            if (!jurisdictionIds.has(input.jurisdictionId))
                throw new RequestError(400, 'Select a valid city or municipality from the Cebu directory.');
            return { name, displayName, type: 'lgu', jurisdictionId: input.jurisdictionId, ownerName, email };
        }
        if (!['public', 'private'].includes(input.schoolSector))
            throw new RequestError(400, 'Choose Public or Private.');
        return { name, displayName, schoolSector: input.schoolSector, ownerName, email };
    }

    function activeOrganization(org) {
        return organizationTypes.includes(org?.type) && org.accountStatus === 'active' &&
            (org.type !== 'lgu' || jurisdictionIds.has(org.jurisdictionId));
    }

    async function provision(identity, input) {
        const data = parseProvision(input);
        const jobRef = db.collection('schoolAdminProvisions').doc(key(data.email));
        const fingerprint = key(JSON.stringify(data));
        const organizationRef = data.schoolId ? organizationsRef.doc(data.schoolId) : organizationsRef.doc();
        const names = data.schoolId ? [] : [
            db.collection('schoolProvisionNames').doc('name_' + key(data.name)),
            db.collection('schoolProvisionNames').doc('short_' + key(data.displayName))
        ];
        if (data.jurisdictionId)
            names.push(db.collection('schoolProvisionNames').doc('jurisdiction_' + data.jurisdictionId));
        const job = await db.runTransaction(async tx => {
            await authorize(tx, identity);
            const previous = (await tx.get(jobRef)).data();
            if (previous) {
                if (previous.fingerprint !== fingerprint)
                    throw new RequestError(409, 'This email is already assigned to an organization account.');
                return previous;
            }
            if (data.schoolId) {
                if (!activeOrganization((await tx.get(organizationRef)).data()))
                    throw new RequestError(400, 'Choose an active organization.');
            } else {
                const reservations = await tx.getAll(...names);
                const existing = await tx.get(organizationsRef.where('type', 'in', organizationTypes));
                if (data.jurisdictionId && (reservations[2].exists ||
                    existing.docs.some(doc => doc.data().type === 'lgu' && doc.data().jurisdictionId === data.jurisdictionId)))
                    throw new RequestError(409, 'An LGU account already covers this city or municipality.');
                if (reservations.some(snap => snap.exists) || existing.docs.some(doc => {
                    const org = doc.data();
                    return normalize(org.name).toLowerCase() === data.name.toLowerCase() ||
                        normalize(org.displayName || org.name).toLowerCase() === data.displayName.toLowerCase();
                })) throw new RequestError(409, 'An organization with this official name or short name already exists.');
                for (const ref of names) tx.create(ref, { jobId: jobRef.id });
            }
            const pending = { fingerprint, uid: 'org_admin_' + randomUUID(), orgId: organizationRef.id, complete: false };
            tx.create(jobRef, pending);
            return pending;
        });
        let account;
        if (!job.complete) {
            try {
                account = await auth.createUser({
                    uid: job.uid, email: data.email, displayName: data.ownerName,
                    password: randomBytes(32).toString('base64url')
                });
            } catch (error) {
                if (!['auth/uid-already-exists', 'auth/email-already-exists'].includes(error.code)) throw error;
                account = await auth.getUser(job.uid).catch(cause => {
                    if (cause.code !== 'auth/user-not-found') throw cause;
                    return null;
                });
                if (account?.email !== data.email) {
                    await db.runTransaction(async tx => {
                        const reserved = (await tx.get(jobRef)).data();
                        if (reserved?.uid !== job.uid || reserved.complete) return;
                        for (const ref of names) tx.delete(ref);
                        tx.delete(jobRef);
                    });
                    throw new RequestError(409, 'This email already belongs to a Firebase account.');
                }
            }
            await db.runTransaction(async tx => {
                const admin = await authorize(tx, identity);
                if ((await tx.get(jobRef)).data()?.complete) return;
                const orgRef = organizationsRef.doc(job.orgId);
                let type = data.type || 'school';
                if (data.schoolId) {
                    const org = (await tx.get(orgRef)).data();
                    if (!activeOrganization(org))
                        throw new RequestError(400, 'The selected organization is no longer active.');
                    type = org.type;
                } else {
                    tx.create(orgRef, {
                        name: data.name, displayName: data.displayName, type,
                        ...(type === 'lgu' ? { jurisdictionId: data.jurisdictionId } : { schoolSector: data.schoolSector }),
                        contactEmail: data.email, ownerName: data.ownerName, accountStatus: 'active',
                        verificationStatus: 'pending', createdAt: new Date().toISOString()
                    });
                }
                tx.create(members.doc(job.uid), {
                    orgId: job.orgId, name: data.ownerName, email: data.email,
                    role: type === 'lgu' ? 'lgu_admin' : data.schoolId ? 'organization_admin' : 'organization_owner', status: 'Active'
                });
                auditEvent(tx, identity, admin, type === 'lgu' ? 'Provisioned LGU administrator' : 'Provisioned school administrator', job.uid, data.email);
                tx.update(jobRef, { complete: true });
            });
        } else {
            account = await auth.getUser(job.uid);
        }
        const member = await db.runTransaction(async tx => {
            await authorize(tx, identity);
            return (await tx.get(members.doc(job.uid))).data();
        }, { readOnly: true });
        const setupLink = member?.status === 'Active' && !member.setupCompletedAt && account.email === data.email ?
            await auth.generatePasswordResetLink(data.email) : null;
        return { orgId: job.orgId, setupLink };
    }

    async function changeOrganization(identity, id, { status, reason }) {
        if (!validId(id) || !['verified', 'suspended', 'pending'].includes(status))
            throw new RequestError(400, 'Choose a valid organization status.');
        await db.runTransaction(async tx => {
            const admin = await authorize(tx, identity);
            const ref = organizationsRef.doc(id);
            const org = (await tx.get(ref)).data();
            if (!organizationTypes.includes(org?.type)) throw new RequestError(404, 'Organization not found.');
            const text = normalize(reason);
            if (status === 'suspended' && (!text || text.length > 500))
                throw new RequestError(400, 'Enter a suspension reason up to 500 characters.');
            if (status === 'verified') {
                if (!activeOrganization(org)) throw new RequestError(400, 'The organization needs active status and a valid scope before verification.');
                if (org.verificationStatus === 'verified') return;
                tx.update(ref, { verificationStatus: 'verified' });
            } else {
                const accountStatus = status === 'suspended' ? 'suspended' : 'active';
                if (org.accountStatus === accountStatus) return;
                tx.update(ref, { accountStatus, suspensionReason: status === 'suspended' ? text : '' });
            }
            auditEvent(tx, identity, admin, { verified: 'Verified organization', suspended: 'Suspended organization', pending: 'Reactivated organization' }[status], id, org.name);
        });
        return {};
    }

    async function changeAccess(identity, id, { status }) {
        if (!validId(id) || !['Active', 'Revoked'].includes(status))
            throw new RequestError(400, 'Choose a valid access status.');
        await db.runTransaction(async tx => {
            const admin = await authorize(tx, identity);
            const ref = members.doc(id);
            const member = (await tx.get(ref)).data();
            if (!organizationRoles.includes(member?.role)) throw new RequestError(404, 'Organization administrator not found.');
            if (member.status === status) return;
            if (status === 'Active' && member.invitedCoAdmin && !member.setupCompletedAt) {
                throw new RequestError(409, 'This co-admin must accept the invitation before receiving access.');
            }
            tx.update(ref, { status });
            auditEvent(tx, identity, admin, status === 'Revoked' ? 'Revoked organization administrator' : 'Restored organization administrator', id, member.name);
        });
        return {};
    }

    function requireAccess(identity) {
        return db.runTransaction(tx => authorize(tx, identity), { readOnly: true });
    }

    return { workspace, provision, changeOrganization, changeAccess, requireAccess };
}

module.exports = { createSystemAdmin };

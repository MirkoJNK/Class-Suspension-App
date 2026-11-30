type FirebaseWorkspace = { session: AdminSession } & (
    { organization: Organization; store: Store } | { platform: PlatformData }
);

const FIREBASE_DELIVERY_MODES: Record<string, string> = {
    both: 'Both',
    face_to_face: 'Face-to-face',
    online: 'Online'
};
const FIREBASE_NOTICE_REASONS = [...INCIDENT_REASONS.slice(0, -1), 'Holiday', 'Other'];

class AdminApiError extends Error {
    constructor(readonly status: number, message: string) {
        super(message);
    }
}

async function adminRequest<T>(path: string, method = 'GET', body?: object): Promise<T> {
    const response = await fetch('/api/admin/' + path, {
        method,
        headers: body ? { 'Content-Type': 'application/json', 'X-Ready-To-Go': '1' } : undefined,
        body: body ? JSON.stringify(body) : undefined,
        credentials: 'same-origin'
    });
    const result = await response.json().catch(() => null);
    if (!response.ok || !result) {
        throw new AdminApiError(response.status, result?.error || 'The workspace is unavailable. Try again.');
    }
    return result as T;
}

function applyFirebaseWorkspace(data: FirebaseWorkspace, desiredRoute: string) {
    session = data.session;
    if ('platform' in data) {
        platform = data.platform;
    } else {
        db = data.store;
        platform = { version: 2, organizations: [data.organization], access: [], events: [] };
    }
    ui.editor = blankEditor();
    ui.loginPassword = '';
    ui.loginVisible = false;
    ui.loginError = '';
    ui.editorDirty = false;
    ui.tab = 'All';
    ui.overviewTab = 'Active';
    pendingPublication = null;
    commitRoute(permittedRoutes().includes(desiredRoute) ? desiredRoute : permittedRoutes()[0], true);
}

async function refreshFirebasePlatform() {
    const data = await adminRequest<FirebaseWorkspace>('session');
    if ('platform' in data) platform = data.platform;
}

async function changeFirebaseCoAdmin(action: 'invite' | 'resend' | 'revoke', member?: Member) {
    if (ui.confirmBusy || !session || session.role === 'system_admin') return;
    ui.confirmBusy = true;
    ui.inviteError = '';
    update();
    try {
        const path = member ? 'co-admins/' + encodeURIComponent(member.id) + (action === 'resend' ? '/resend' : '') : 'co-admins';
        const result = await adminRequest<{ delivery?: string }>(path, action === 'revoke' ? 'DELETE' : 'POST',
            action === 'invite' ? { email: ui.inviteEmail, role: ui.inviteRole } : {});
        if (action === 'invite') ui.inviteEmail = '';
        const workspace = await adminRequest<FirebaseWorkspace>('session').catch(() => null);
        if (workspace && 'store' in workspace && workspace.session.orgId === session?.orgId) {
            db.members = workspace.store.members;
            db.events = workspace.store.events;
        }
        ui.modal = null;
        if (action === 'revoke') toast(member?.status === 'Invited' ? 'Invitation cancelled.' : 'Co-admin removed.');
        else if (result.delivery === 'sent') toast('Firebase accepted the invitation email request.');
        else if (result.delivery === 'pending') toast('An invitation was requested recently.');
        else toast('Invitation saved. Email delivery could not be confirmed. Use Resend to try again.', 'error');
        if (!workspace) toast('Refresh to see the latest co-admin list.', 'error');
    } catch (error) {
        const message = error instanceof Error ? error.message : 'Could not update this invitation.';
        if (action === 'invite') ui.inviteError = message;
        else toast(message, 'error');
    } finally {
        ui.confirmBusy = false;
        update();
    }
}

async function changeFirebaseCampus(id: string | undefined, method: 'POST' | 'PATCH' | 'DELETE', input: object) {
    if (ui.confirmBusy) return;
    ui.confirmBusy = true;
    update();
    try {
        const { campus, event } = await adminRequest<{ campus: Campus; event: Activity }>(
            id ? 'campuses/' + encodeURIComponent(id) : 'campuses', method, input);
        db.campuses = id ? db.campuses.map(current => current.id === id ? campus : current) : [...db.campuses, campus];
        db.events = [event, ...db.events];
        ui.confirmBusy = false;
        dismissModal();
        toast(method === 'DELETE' ? 'Campus deleted.' : id ? 'Campus updated.' : 'Campus added.');
    } catch (error) {
        toast(error instanceof Error ? error.message : 'Could not save the campus.', 'error');
    } finally {
        ui.confirmBusy = false;
        update();
    }
}

async function provisionFirebaseOrganizationAdmin() {
    if (ui.confirmBusy) return;
    ui.confirmBusy = true;
    update();
    try {
        const organization = ui.orgExistingId ? { organizationId: ui.orgExistingId } : {
            type: ui.orgType, name: ui.orgName, displayName: ui.orgShortName,
            ...(ui.orgType === 'lgu' ? { jurisdictionId: ui.orgJurisdiction } : { schoolSector: ui.orgSector })
        };
        const { setupLink } = await adminRequest<{ setupLink: string | null }>('system/organization-admins', 'POST', {
            ...organization, ownerName: ui.orgOwner, email: ui.orgEmail
        });
        await refreshFirebasePlatform().catch(() => toast('Account created. Refresh to see the updated list.', 'error'));
        go('account-access', true);
        ui.schoolSetupLink = setupLink || '';
        if (setupLink) ui.modal = { type: 'setup-link', title: 'Share the password setup link' };
        else toast('Administrator account already created.');
    } catch (error) {
        ui.orgError = error instanceof Error ? error.message : 'Could not create the administrator account.';
        ui.modal = null;
    } finally {
        ui.confirmBusy = false;
        update();
    }
}

async function updateFirebasePlatform(path: string, payload: object, message: string) {
    try {
        await adminRequest(path, 'PATCH', payload);
        await refreshFirebasePlatform();
        ui.modal = null;
        toast(message);
    } catch (error) {
        ui.modal = null;
        toast(error instanceof Error ? error.message : 'Could not save the change.', 'error');
    }
}

async function restoreFirebaseWorkspace(desiredRoute: string) {
    ui.loginBusy = true;
    update();
    try {
        applyFirebaseWorkspace(await adminRequest<FirebaseWorkspace>('session'), desiredRoute);
    } catch (error) {
        if (!(error instanceof AdminApiError && error.status === 401))
            ui.loginError = error instanceof Error ? error.message : 'Could not restore your session.';
    } finally {
        ui.loginBusy = false;
        update();
    }
}

async function signInWithFirebase() {
    if (ui.loginBusy) return;
    ui.loginBusy = true;
    ui.loginError = '';
    update();
    try {
        const workspace = await adminRequest<FirebaseWorkspace>('session', 'POST', {
            email: ui.loginEmail,
            password: ui.loginPassword
        });
        applyFirebaseWorkspace(workspace, 'overview');
    } catch (error) {
        ui.loginError = error instanceof Error ? error.message : 'Could not sign in.';
    } finally {
        ui.loginPassword = '';
        ui.loginBusy = false;
        update();
    }
}

let pendingPublication: { fingerprint: string; requestId: string } | null = null;

async function publishFirebaseNotice(n: Notice, saveAsDraft = false) {
    update();
    try {
        const draft = {
            type: n.type, title: n.title, details: n.details,
            campusIds: n.campusIds, levels: n.levels, mode: n.mode,
            reason: n.reason, otherReason: n.otherReason,
            effectiveFrom: n.effectiveFrom, effectiveUntil: n.effectiveUntil,
            arrangement: n.arrangement, window: n.window, neutralResumption: n.neutralResumption,
            jurisdictionId: n.jurisdictionId, schoolSectors: n.schoolSectors,
            ...(saveAsDraft ? { draft: true } : n.publishAt ? { publishAt: n.publishAt } : {})
        };
        const editId = ui.editingId;
        const fingerprint = JSON.stringify([editId, ui.editingVersion, draft]);
        if (pendingPublication?.fingerprint !== fingerprint) {
            pendingPublication = { fingerprint, requestId: window.crypto.randomUUID() };
        }
        const { notice, event } = await adminRequest<{ notice: Notice; event: Activity }>(
            editId ? 'announcements/' + encodeURIComponent(editId) : 'announcements', editId ? 'PATCH' : 'POST',
            { ...draft, requestId: pendingPublication.requestId, ...(editId ? { version: ui.editingVersion } : {}) });
        db.announcements = [notice, ...db.announcements.filter(item => item.id !== notice.id)];
        db.events = [event, ...db.events.filter(item => item.id !== event.id)];
        pendingPublication = null;
        ui.editorDirty = false;
        ui.editingId = '';
        ui.editingVersion = 0;
        ui.editingLifecycle = '';
        ui.editor = blankEditor();
        ui.tab = saveAsDraft ? 'Draft' : notice.lifecycle === 'scheduled' ? 'Scheduled' : 'All';
        go('announcements', true);
        toast(saveAsDraft ? 'Draft saved.' : notice.lifecycle === 'scheduled' ? 'Announcement scheduled.' :
            editId ? 'Announcement saved.' : 'Announcement published.');
    } catch (error) {
        toast(error instanceof Error ? error.message : 'Could not publish. Try again.', 'error');
    } finally {
        ui.confirmBusy = false;
        update();
    }
}

async function cancelFirebaseNotice(current: Notice) {
    if (ui.confirmBusy) return;
    ui.confirmBusy = true;
    update();
    try {
        const { notice, event } = await adminRequest<{ notice: Notice; event: Activity }>(
            'announcements/' + encodeURIComponent(current.id), 'DELETE', { version: current.version });
        db.announcements = db.announcements.map(item => item.id === notice.id ? notice : item);
        db.events = [event, ...db.events.filter(item => item.id !== event.id)];
        ui.confirmBusy = false;
        dismissModal();
        toast('Announcement cancelled.');
    } catch (error) {
        toast(error instanceof Error ? error.message : 'Could not cancel the announcement.', 'error');
    } finally {
        ui.confirmBusy = false;
        update();
    }
}

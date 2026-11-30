let route = location.hash.replace(/^#\/?/, '') || 'signin';
let ui = {
    tab: 'All',
    overviewTab: 'Active',
    search: '',
    typeFilter: 'All types',
    dateFilter: 'All dates',
    auditAdmin: 'All admins',
    auditAction: 'All actions',
    auditFrom: '',
    auditTo: '',
    editor: blankEditor(),
    editorDirty: false,
    editingId: '',
    editingVersion: 0,
    editingOrg: '',
    legacyResumeConversion: false,
    editingLifecycle: '' as Lifecycle | '',
    validation: {} as Validation,
    modal: null as Modal | null,
    dialogCampus: null as Campus | null,
    inviteEmail: '',
    inviteRole: 'Admin',
    inviteError: '',
    loginEmail: '',
    loginPassword: '',
    loginVisible: false,
    loginError: '',
    loginBusy: false,
    drawer: false,
    toastText: '',
    toastKind: 'success',
    toastTimer: 0,
    focusCancelId: '',
    pendingRoute: '' as string,
    skipNextHash: '' as string,
    historyIndex: 0,
    pendingHistoryDirection: 0,
    committingHistory: false,
    modalOrigin: null as HTMLElement | null,
    platformQuery: '',
    platformTypeFilter: 'All types',
    orgEditId: '',
    orgExistingId: '',
    schoolSetupLink: '',
    suspensionReason: '',
    orgName: '',
    orgShortName: '',
    orgType: 'school' as OrgKind,
    orgEmail: '',
    orgOwner: '',
    orgJurisdiction: '',
    orgSector: '' as SchoolSector | '',
    orgError: '',
    platformView: '',
    geoQuery: '',
    geoOpen: false,
    geoFocusIndex: 0,
    reviewFingerprint: '',
    confirmBusy: false,
    externalNotice: null as Notice | null,
    externalScope: '',
    policyDecision: null as PolicyDecision | null,
    policyProposed: null as {
        campusIds: string[];
        levels: string[];
        schoolSectors?: SchoolSector[];
    } | null,
    policyRecheckMessage: '',
};
function toast(message: string, kind = 'success') {
    ui.toastText = message;
    ui.toastKind = kind;
    update();
    if (ui.toastTimer)
        clearTimeout(ui.toastTimer);
    ui.toastTimer = window.setTimeout(() => { ui.toastText = ''; update(); }, 3500);
}
function update() {
    if (ui.modal && !ui.modalOrigin && typeof HTMLElement !== 'undefined' && document.activeElement instanceof HTMLElement && !document.querySelector('.dialog'))
        ui.modalOrigin = document.activeElement;
    ReactDOM.render(<App />, document.getElementById('app'));
    scheduleOverviewBoundaryRefresh();
    if (ui.modal) {
        const dialog = document.querySelector<HTMLElement>('.dialog');
        if (dialog && !dialog.contains(document.activeElement)) {
            dialog.focus();
        }
    }
}
let overviewTimer: any = null;
function scheduleOverviewBoundaryRefresh() {
    if (overviewTimer !== null) {
        clearTimeout(overviewTimer);
        overviewTimer = null;
    }
    if (!['overview', 'announcements'].includes(route) || document.visibilityState !== 'visible')
        return;
    const now = Date.now();
    const sources = [
        ...db.announcements,
        ...(db.organization.type === 'school' ? platform.organizations.filter(o => o.type === 'lgu').flatMap(o => loadWorkspaceStore(o.id).announcements) : [])
    ];
    const boundaries = sources.filter(n => n.lifecycle === 'published' && !timelessResumption(n)).flatMap(n => [Date.parse(statusInterval(n).from), Date.parse(statusInterval(n).to)]).filter(t => Number.isFinite(t) && t > now).sort((a, b) => a - b);
    if (boundaries.length) {
        overviewTimer = setTimeout(() => {
            overviewTimer = null;
            if (['overview', 'announcements'].includes(route) && !ui.editorDirty)
                update();
        }, Math.min(Math.max(80, boundaries[0] - now + 80), 2147480000));
        overviewTimer?.unref?.();
    }
}
window.addEventListener('storage', (event: StorageEvent) => {
    if (FIREBASE_ADMIN_ENABLED)
        return;
    if (event.key === DIRECTORY_KEY) {
        platform = loadPlatform();
    }
    if ((event.key === DIRECTORY_KEY || event.key?.startsWith(ORG_KEY_PREFIX)) && route === 'overview' && !ui.editorDirty && session?.role !== 'system_admin') {
        if (ui.modal?.type === 'lgu-detail' && ui.externalNotice && !applicableLGUNotices().some(x => x.notice.orgId === ui.externalNotice?.orgId && x.notice.id === ui.externalNotice?.id)) {
            ui.modal = null;
            ui.externalNotice = null;
            ui.externalScope = '';
        }
        update();
    }
});
window.addEventListener('focus', () => {
    if (route === 'overview' && !ui.editorDirty && session?.role !== 'system_admin')
        update();
});
if (typeof document.addEventListener === 'function')
    document.addEventListener('visibilitychange', () => {
        if (document.visibilityState === 'visible' && route === 'overview' && !ui.editorDirty)
            update();
    });
function isPreview() {
    return DEV_ENABLED && !!session && (session.role === 'system_admin' || !!platform.organizations.find(o => o.id === session?.orgId && o.status === 'verified'));
}
function hasAdminWorkspace() {
    return isPreview() || (FIREBASE_ADMIN_ENABLED && session?.devOnly === false);
}
const schoolRoutes = ['overview', 'new-announcement', 'announcements', 'campuses', 'co-admins', 'audit-log'];
const lguRoutes = ['overview', 'new-announcement', 'announcements', 'co-admins', 'audit-log'];
const systemRoutes = ['organizations', 'create-account', 'account-access'];
function permittedRoutes() {
    if (FIREBASE_ADMIN_ENABLED)
        return session?.role === 'system_admin' ? systemRoutes :
            session?.role === 'lgu_admin' ? ['overview', 'new-announcement', 'announcements', 'audit-log'] :
            ['overview', 'new-announcement', 'announcements', 'campuses', 'audit-log'];
    return session?.role === 'system_admin' ? systemRoutes : db.organization.type === 'lgu' ? lguRoutes : schoolRoutes;
}
function permitted(next: string) { return next === 'signin' || (hasAdminWorkspace() && permittedRoutes().includes(next)); }
function commitRoute(next: string, replace = false) {
    if (!permitted(next)) {
        next = hasAdminWorkspace() ? permittedRoutes()[0] : 'signin';
    }
    ui.drawer = false;
    ui.modal = null;
    ui.modalOrigin = null;
    ui.pendingRoute = '';
    ui.pendingHistoryDirection = 0;
    ui.focusCancelId = '';
    route = next;
    const nextHash = '#/' + next;
    if (location.hash !== nextHash) {
        if (typeof history !== 'undefined' && history.pushState) {
            const index = replace ? ui.historyIndex : ui.historyIndex + 1;
            const state = { rtgIndex: index, rtgRoute: next };
            if (replace)
                history.replaceState(state, '', nextHash);
            else
                history.pushState(state, '', nextHash);
            ui.historyIndex = index;
        }
        else {
            ui.skipNextHash = nextHash;
            location.hash = '/' + next;
        }
    }
    window.scrollTo?.(0, 0);
    update();
    if (typeof requestAnimationFrame === 'function')
        requestAnimationFrame(() => document.getElementById('dashboard-main')?.focus?.({ preventScroll: true }));
}
function guardLeaving(next: string, historyDirection = 0) {
    ui.modalOrigin = typeof document !== 'undefined' && typeof HTMLElement !== 'undefined' && document.activeElement instanceof HTMLElement ? document.activeElement : null;
    ui.pendingRoute = next;
    ui.pendingHistoryDirection = historyDirection;
    ui.modal = {
        type: 'confirm',
        title: 'Leave this announcement?',
        message: 'Unsaved changes will be lost.',
        safeLabel: 'Keep editing',
        actionLabel: 'Leave page',
        action: () => {
            const destination = ui.pendingRoute;
            const direction = ui.pendingHistoryDirection;
            ui.modal = null;
            ui.pendingRoute = '';
            ui.pendingHistoryDirection = 0;
            ui.editorDirty = false;
            ui.validation = {};
            if (destination === 'signin') {
                signOut();
                return;
            }
            if (direction && typeof history !== 'undefined' && history.go) {
                ui.committingHistory = true;
                // Reuse the original browser history entry rather than adding an extra page.
                history.go(direction);
                update();
                return;
            }
            commitRoute(destination);
        }
    };
    update();
}
function go(next: string, force = false) {
    const normalized = next.replace(/^#?\/?/, '');
    if (!permitted(normalized)) {
        toast('This page is not available for your account.', 'error');
        return;
    }
    if (!force && route === 'new-announcement' && ui.editorDirty && normalized !== 'new-announcement') {
        guardLeaving(normalized);
        return;
    }
    commitRoute(normalized);
}
window.addEventListener('hashchange', () => {
    const next = location.hash.replace(/^#\/?/, '') || 'signin';
    if (ui.skipNextHash && location.hash === ui.skipNextHash) {
        ui.skipNextHash = '';
        return;
    }
    if (ui.committingHistory) {
        ui.committingHistory = false;
        ui.historyIndex = typeof history !== 'undefined' && history.state?.rtgIndex !== undefined ? history.state.rtgIndex : ui.historyIndex;
        if (!permitted(next)) {
            commitRoute(hasAdminWorkspace() ? permittedRoutes()[0] : 'signin', true);
            return;
        }
        route = next;
        ui.modal = null;
        ui.drawer = false;
        window.scrollTo?.(0, 0);
        update();
        return;
    }
    if (!permitted(next)) {
        commitRoute(hasAdminWorkspace() ? permittedRoutes()[0] : 'signin', true);
        return;
    }
    if (route === 'new-announcement' && ui.editorDirty && next !== 'new-announcement') {
        const fromIndex = ui.historyIndex;
        const toIndex = typeof history !== 'undefined' && history.state?.rtgIndex !== undefined ? history.state.rtgIndex : fromIndex - 1;
        const direction = toIndex < fromIndex ? -1 : 1;
        // Restore the original editor history entry WITHOUT rewriting the page we are leaving for.
        ui.skipNextHash = '#/' + route;
        if (typeof history !== 'undefined' && history.go)
            history.go(-direction);
        else
            location.hash = '/' + route;
        guardLeaving(next, direction);
        return;
    }
    ui.historyIndex = typeof history !== 'undefined' && history.state?.rtgIndex !== undefined ? history.state.rtgIndex : ui.historyIndex;
    route = next;
    ui.modal = null;
    ui.drawer = false;
    window.scrollTo?.(0, 0);
    update();
});
window.addEventListener('beforeunload', (e) => {
    if (ui.editorDirty) {
        e.preventDefault();
        e.returnValue = '';
    }
});
function activateDevelopmentSession(orgId: 'system' | string) {
    if (!DEV_ENABLED)
        return;
    platform = loadPlatform();
    const org = platform.organizations.find(x => x.id === orgId);
    if (orgId !== 'system' && (!org || org.status !== 'verified')) {
        ui.loginError = 'This organization cannot access the dashboard yet.';
        update();
        return;
    }
    const member = orgId === 'system' ? null : platform.access.find(m => m.orgId === orgId && m.status === 'Active');
    if (orgId !== 'system' && !member) {
        ui.loginError = 'No active administrator is assigned to this organization.';
        update();
        return;
    }
    session = orgId === 'system' ? {
        uid: 'platform-admin-dev',
        displayName: 'System Administrator',
        email: '',
        role: 'system_admin',
        devOnly: true
    } : {
        uid: member!.id,
        orgId,
        displayName: member!.name,
        email: member!.email,
        role: member!.role,
        devOnly: true
    };
    sessionStorage.setItem(ACCESS_KEY, JSON.stringify(session));
    if (orgId !== 'system')
        db = loadWorkspaceStore(orgId);
    ui.modal = null;
    ui.editorDirty = false;
    ui.editingId = '';
    ui.editingVersion = 0;
    ui.editingOrg = '';
    ui.editingLifecycle = '';
    ui.editor = blankEditor();
    ui.toastText = '';
    ui.tab = 'All';
    ui.overviewTab = 'Active';
    commitRoute(orgId === 'system' ? 'organizations' : 'overview', true);
}
async function signOut() {
    if (FIREBASE_ADMIN_ENABLED) {
        if (ui.confirmBusy)
            return;
        try {
            await adminRequest('session', 'DELETE', {});
        } catch {
            toast('Could not sign out. Try again.', 'error');
            return;
        }
        pendingPublication = null;
        ui.schoolSetupLink = '';
    }
    session = null;
    sessionStorage.removeItem(ACCESS_KEY);
    ui.modal = null;
    ui.editorDirty = false;
    ui.toastText = '';
    commitRoute('signin', true);
}

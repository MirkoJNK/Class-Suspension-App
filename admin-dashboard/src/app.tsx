function App() {
    const authorized = hasAdminWorkspace();
    if (!authorized || route === 'signin')
        return <>
        <SignIn />
        <ModalView />
        {ui.toastText && <div className={'toast ' + (ui.toastKind === 'error' ? 'error' : '')} role="status">
            {ui.toastText}
        </div>}
    </>;
    if (!permittedRoutes().includes(route))
        return <WorkspaceShell><AccessDenied /></WorkspaceShell>;
    let page: any;
    switch (route) {
        case 'overview':
            page = <Overview />;
            break;
        case 'new-announcement':
            page = <Editor />;
            break;
        case 'announcements':
            page = <Announcements />;
            break;
        case 'campuses':
            page = <Campuses />;
            break;
        case 'co-admins':
            page = <CoAdmins />;
            break;
        case 'audit-log':
            page = <AuditLog />;
            break;
        case 'organizations':
            page = <Organizations />;
            break;
        case 'create-account':
            page = <CreateAccount />;
            break;
        case 'account-access':
            page = <AccountAccess />;
            break;
        default: page = <AccessDenied />;
    }
    return <>
        <WorkspaceShell>{page}</WorkspaceShell>
        <ModalView />
        {ui.toastText && <div className={'toast ' + (ui.toastKind === 'error' ? 'error' : '')} role="status">
            {ui.toastText}
        </div>}
    </>;
}
window.addEventListener('keydown', (e: KeyboardEvent) => {
    if (!ui.modal)
        return;
    if (e.key === 'Escape') {
        e.preventDefault();
        dismissModal();
        return;
    }
    if (e.key === 'Tab') {
        const root = document.querySelector('.dialog');
        const candidates = Array.from(root?.querySelectorAll<HTMLElement>('button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled]), a[href]') || []);
        if (!candidates.length)
            return;
        const first = candidates[0], last = candidates[candidates.length - 1];
        if (e.shiftKey && document.activeElement === first) {
            e.preventDefault();
            last.focus();
        }
        else if (!e.shiftKey && document.activeElement === last) {
            e.preventDefault();
            first.focus();
        }
    }
});
// Pause the decorative sign-in mascot when its browser tab is not visible.
const syncSignInVisibility = () => document.documentElement?.classList?.toggle('rtg-tab-hidden', document.hidden);
if (typeof document.addEventListener === 'function') {
    document.addEventListener('visibilitychange', syncSignInVisibility);
    syncSignInVisibility();
}
if (!location.hash)
    location.hash = '/signin';
route = location.hash.replace(/^#\/?/, '') || 'signin';
const initialAdminRoute = route;
if (!hasAdminWorkspace() && route !== 'signin')
    route = 'signin';
else if (isPreview() && !permittedRoutes().includes(route) && route !== 'signin')
    route = permittedRoutes()[0];
if (typeof history !== 'undefined' && history.replaceState) {
    const index = typeof history.state?.rtgIndex === 'number' ? history.state.rtgIndex : 0;
    ui.historyIndex = index;
    history.replaceState({ rtgIndex: index, rtgRoute: route }, '', '#/' + route);
}
update();
if (FIREBASE_ADMIN_ENABLED)
    void restoreFirebaseWorkspace(initialAdminRoute);

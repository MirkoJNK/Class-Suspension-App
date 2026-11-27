const routes = [
    { id: 'overview', label: 'Overview', icon: 'overview' },
    { id: 'new-announcement', label: 'New announcement', icon: 'plus' },
    { id: 'announcements', label: 'Announcements', icon: 'file' },
    { id: 'campuses', label: 'Campuses', icon: 'school' },
    { id: 'co-admins', label: 'Co-admins', icon: 'users' },
    { id: 'audit-log', label: 'Audit log', icon: 'audit' },
    { id: 'organizations', label: 'Organizations', icon: 'school' },
    { id: 'create-account', label: 'Create account', icon: 'plus' },
    { id: 'account-access', label: 'Account access', icon: 'users' }
];
function Btn({ children, onClick, kind = 'primary', disabled = false, icon = '', title = '', type = 'button' }: {
    children?: any;
    onClick?: () => void;
    kind?: 'primary' | 'secondary' | 'ghost' | 'danger';
    disabled?: boolean;
    icon?: string;
    title?: string;
    type?: string;
}) { return <button type={type} title={title || undefined} className={kind + '-btn'} onClick={onClick} disabled={disabled}>{icon && <Icon name={icon} size={17}/>} {children}</button>; }
function PageHead({ title, children, date = false }: {
    title: string;
    children?: any;
    date?: boolean;
}) {
    return <div className="page-head">
        <div>
            <h1>{title}</h1>
            {date && <p className="date-line">{fullDateFmt.format(new Date())}</p>}
        </div>
        {children && <div className="head-actions">{children}</div>}
    </div>;
}
function TableEmpty({ message = 'No records match these filters.', reset }: {
    message?: string;
    reset?: () => void;
}) {
    return <div className="empty">
        <strong>{message}</strong>
        {reset && <Btn kind="ghost" onClick={reset}>Clear filters</Btn>}
    </div>;
}
function WorkspaceShell({ children }: {
    children?: any;
}) {
    const links = routes.filter(x => permittedRoutes().includes(x.id));
    const org = session?.role === 'system_admin' ? null : platform.organizations.find(x => x.id === session?.orgId);
    const roleName = session?.role === 'system_admin' ? 'System administrator' : session?.role === 'lgu_admin' ? 'LGU administrator' : session?.role === 'organization_owner' ? 'Organization owner' : 'Organization admin';
    const initials = (session?.displayName || '').split(/\s+/).filter(Boolean).map(n => n[0]).slice(0, 2).join('').toUpperCase();
    return <div className="app-shell">
        <div className={'mobile-overlay ' + (ui.drawer ? 'show' : '')} onClick={() => { ui.drawer = false; update(); }}></div>
        <aside className={'sidebar ' + (ui.drawer ? 'open' : '')}>
  <div className="brand">
                <img src="assets/soft-cloud.svg" className="brand-cloud" alt=""/>
                <div>
                    <div className="brand-name">Ready to Go</div>
                    <div className="brand-sub">Admin workspace</div>
                </div>
            </div>
  <div className="org-block">
                <div className="org-name">
                    {org?.displayName || 'Ready to Go'}
                    {org?.verified && <span className="org-verified" aria-label="Verified organization" title="Verified organization">
                        <Icon name="check" size={14}/>
                    </span>}
                </div>
                <div className="org-sub">
                    {!org ? 'System administration' : org.name === org.displayName ? (org.type === 'lgu' ? JURISDICTIONS.find(x => x.id === org.jurisdictionId)?.name || 'Assigned jurisdiction' : 'Organization account') : org.name}
                </div>
            </div>
  <nav className="sidebar-nav" aria-label="Admin navigation">
                {links.map(link => <a key={link.id} href={'#/' + link.id} className={'nav-link ' + (route === link.id ? 'active' : '')} aria-current={route === link.id ? 'page' : undefined} onClick={(e: any) => {
                e.preventDefault();
                if (link.id === 'create-account')
                    initOrgForm();
                go(link.id);
            }}>
                    <Icon name={link.icon}/>
                    <span>{link.label}</span>
                </a>)}
            </nav>
  <div className="sidebar-bottom">
                <div className="account-row">
                    <span className="account-initials" aria-hidden="true">{initials}</span>
                    <div>
                        <div className="session-name">{session?.displayName}</div>
                        <div className="session-sub">{roleName}</div>
                    </div>
                </div>
                <button className="text-btn" onClick={() => route === 'new-announcement' && ui.editorDirty ? guardLeaving('signin') : signOut()}>Sign out</button>
            </div>
 </aside>
        <div className="workspace-main">
            <header className="mobile-topline">
                <button className="icon-btn menu-toggle" aria-label="Open navigation" onClick={() => { ui.drawer = true; update(); }}>
                    <Icon name="menu"/>
                </button>
                <span className="mobile-brand">Ready to Go</span>
            </header>
            <main className="content" id="dashboard-main" tabIndex={-1}>{children}</main>
        </div>
    </div>;
}

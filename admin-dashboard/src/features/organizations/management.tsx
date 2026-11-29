function organizationLabel(org: Organization) { return org.type === 'lgu' ? 'LGU' : 'School / University'; }
function orgJurisdiction(org: Organization) { return JURISDICTIONS.find(j => j.id === org.jurisdictionId)?.name || '—'; }
function initOrgForm(org?: Organization) {
    orgReviewSnapshot = undefined;
    ui.orgEditId = org?.id || '';
    ui.orgExistingId = '';
    ui.orgName = org?.name || '';
    ui.orgShortName = org?.displayName || org?.name || '';
    ui.orgType = org?.type || 'school';
    ui.orgEmail = org?.contactEmail || '';
    ui.orgOwner = org?.ownerName || '';
    ui.orgJurisdiction = canonicalGeo(org?.jurisdictionId) || '';
    ui.orgSector = org?.schoolSector || '';
    ui.orgError = '';
}
function validateOrganization(): string {
    if (FIREBASE_ADMIN_ENABLED) {
        if (!ui.orgOwner.trim()) return 'Enter the administrator’s name.';
        if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(ui.orgEmail.trim())) return 'Enter a valid administrator email.';
        if (ui.orgExistingId) {
            const org = platform.organizations.find(o => o.id === ui.orgExistingId);
            return org && organizationAccountStatus(org) === 'Active' ? '' : 'Choose an active organization.';
        }
    }
    if (!ui.orgName.trim())
        return 'Enter the organization name.';
    if (!ui.orgShortName.trim())
        return 'Enter a short name.';
    if (ui.orgShortName.trim().length > 40)
        return 'Short name must be 40 characters or fewer.';
    if (platform.organizations.some(o => o.id !== ui.orgEditId && (o.displayName || o.name).trim().toLowerCase() === ui.orgShortName.trim().replace(/\s+/g, ' ').toLowerCase()))
        return 'This short name is already in use.';
    if (!ui.orgOwner.trim())
        return 'Enter the administrator’s name.';
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(ui.orgEmail.trim()))
        return 'Enter a valid contact email.';
    if (ui.orgType === 'school' && !['public', 'private'].includes(ui.orgSector))
        return 'Choose Public or Private.';
    if (ui.orgType === 'lgu' && !JURISDICTIONS.some(j => j.id === ui.orgJurisdiction))
        return 'Select an authorized city or municipality.';
    const duplicate = platform.organizations.some(o => o.id !== ui.orgEditId && o.name.toLowerCase() === ui.orgName.trim().toLowerCase());
    if (duplicate)
        return 'This organization already exists.';
    if (ui.orgType === 'lgu' && platform.organizations.some(o => o.id !== ui.orgEditId && o.type === 'lgu' && o.jurisdictionId === ui.orgJurisdiction))
        return 'An LGU account already covers this jurisdiction.';
    if (platform.access.some(m => m.orgId !== ui.orgEditId && m.email.toLowerCase() === ui.orgEmail.trim().toLowerCase()))
        return 'This email is already assigned to an account.';
    const previous = platform.organizations.find(o => o.id === ui.orgEditId);
    if (previous && (previous.type !== ui.orgType || previous.jurisdictionId !== (ui.orgType === 'lgu' ? ui.orgJurisdiction : undefined)))
        return 'Changing an existing organization’s type or jurisdiction needs a separate authorized workflow.';
    return '';
}
let orgReviewSnapshot: string | undefined;
function systemAdminCurrent(): boolean {
    const fresh = loadSession();
    return DEV_ENABLED && session?.role === 'system_admin' && fresh?.role === 'system_admin' && fresh.uid === session.uid;
}
function platformCurrent(): boolean {
    try {
        return localStorage.getItem(DIRECTORY_KEY) === null || JSON.stringify(loadPlatform()) === JSON.stringify(platform);
    }
    catch {
        return false;
    }
}
function commitOrganization(): void {
    if (FIREBASE_ADMIN_ENABLED) {
        if (session?.role === 'system_admin') void provisionFirebaseOrganizationAdmin();
        return;
    }
    if (!systemAdminCurrent()) {
        ui.modal = null;
        return;
    }
    if (!platformCurrent() || (orgReviewSnapshot !== undefined && orgReviewSnapshot !== JSON.stringify(platform)) || (ui.orgEditId && !platform.organizations.some(o => o.id === ui.orgEditId))) {
        orgReviewSnapshot = undefined;
        ui.modal = null;
        toast('Organization data changed. Reopen the form and try again.', 'error');
        return;
    }
    orgReviewSnapshot = undefined;
    const error = validateOrganization();
    if (error) {
        ui.orgError = error;
        ui.modal = null;
        update();
        return;
    }
    const existing = platform.organizations.find(o => o.id === ui.orgEditId);
    const id = existing?.id || randomId('org');
    const org: Organization = {
        id,
        name: ui.orgName.trim().replace(/\s+/g, ' '),
        displayName: ui.orgShortName.trim().replace(/\s+/g, ' '),
        type: ui.orgType,
        schoolSector: ui.orgType === 'school' ? ui.orgSector || undefined : undefined,
        jurisdictionId: ui.orgType === 'lgu' ? ui.orgJurisdiction : undefined,
        verified: existing?.verified || false,
        verificationStatus: existing?.verificationStatus || 'pending',
        accountStatus: existing?.accountStatus || 'active',
        status: existing?.status || 'pending',
        contactEmail: ui.orgEmail.trim().toLowerCase(),
        ownerName: ui.orgOwner.trim(),
        createdAt: existing?.createdAt || new Date().toISOString()
    };
    const before = platform;
    platform = {
        ...platform,
        organizations: existing ? platform.organizations.map(o => o.id === id ? org : o) : [...platform.organizations, org],
        access: existing ? platform.access.map(m => m.orgId === id && m.role !== 'organization_admin' ? { ...m, name: org.ownerName, email: org.contactEmail } : m) : [
            ...platform.access,
            {
                id: randomId('access'),
                orgId: id,
                name: org.ownerName,
                email: org.contactEmail,
                role: org.type === 'lgu' ? 'lgu_admin' : 'organization_owner',
                status: 'Active'
            }
        ]
    };
    platformAudit(existing ? 'Edited organization' : 'Created organization', org.name + (existing?.schoolSector !== org.schoolSector ? ' / School type: ' + (org.schoolSector || 'n/a') : ''));
    if (!savePlatform()) {
        platform = before;
        ui.modal = null;
        toast('Could not save the organization.', 'error');
        return;
    }
    ui.modal = null;
    ui.orgEditId = '';
    go('organizations', true);
    toast(existing ? 'Organization updated.' : 'Organization created.');
}
function reviewOrganization() {
    orgReviewSnapshot = JSON.stringify(platform);
    ui.orgError = validateOrganization();
    if (ui.orgError) {
        update();
        return;
    }
    ui.modal = { type: 'provision', title: ui.orgExistingId ? 'Review administrator account' :
        ui.orgEditId ? 'Review changes' : 'Review new organization' };
    update();
}
function changeOrgStatus(orgId: string, status: 'verified' | 'suspended' | 'pending') {
    if (FIREBASE_ADMIN_ENABLED) {
        void updateFirebasePlatform('system/organizations/' + orgId, { status, reason: status === 'suspended' ? ui.suspensionReason : undefined },
            status === 'verified' ? 'Organization verified.' : status === 'suspended' ? 'Organization suspended.' : 'Organization reactivated.');
        return;
    }
    if (!systemAdminCurrent())
        return;
    if (!platformCurrent()) {
        ui.modal = null;
        toast('Organization data changed. Reopen the details.', 'error');
        return;
    }
    const existing = platform.organizations.find(o => o.id === orgId);
    if (!existing)
        return;
    if ((status === 'suspended' && organizationAccountStatus(existing) === 'Suspended') || (status === 'pending' && organizationAccountStatus(existing) === 'Active'))
        return;
    const before = platform;
    const updated = normalizedOrganization(existing);
    // Suspend/reactivate changes account access only; verification provenance is retained.
    const next: Organization = status === 'suspended' ? { ...updated, accountStatus: 'suspended', status: 'suspended' } :
        status === 'verified' ? {
            ...updated,
            verificationStatus: 'verified',
            verified: true,
            status: 'verified',
            accountStatus: 'active'
        } :
            { ...updated, accountStatus: 'active', status: updated.verified ? 'verified' : 'pending' };
    platform = { ...platform, organizations: platform.organizations.map(o => o.id === orgId ? next : o) };
    platformAudit(status === 'suspended' ? 'Suspended' : status === 'verified' ? 'Verified' : 'Reactivated', existing.name);
    if (!savePlatform()) {
        platform = before;
        ui.modal = null;
        toast('Could not save the change.', 'error');
        return;
    }
    ui.modal = null;
    toast(status === 'suspended' ? 'Organization suspended.' : status === 'verified' ? 'Verification updated.' : 'Organization reactivated.');
    update();
}
function Organizations() {
    const list = platform.organizations.filter(o => (ui.platformTypeFilter === 'All types' || (ui.platformTypeFilter === 'LGU' ? o.type === 'lgu' : o.type === 'school')) && [o.name, o.displayName, o.contactEmail, orgJurisdiction(o)].some(t => t.toLowerCase().includes(ui.platformQuery.toLowerCase().trim())));
    const selected = platform.organizations.find(o => o.id === ui.platformView);
    return <>
        <PageHead title="Organizations">
            <Btn icon="plus" onClick={() => { initOrgForm(); go('create-account'); }}>Create account</Btn>
        </PageHead>
 <div className="filters">
            <input className="field grow" aria-label="Search organizations" placeholder="Search organizations" value={ui.platformQuery} onChange={(e: any) => { ui.platformQuery = e.target.value; update(); }}/>
            <select className="select-field" aria-label="Organization type" value={ui.platformTypeFilter} onChange={(e: any) => { ui.platformTypeFilter = e.target.value; update(); }}>
                <option>All types</option>
                <option>School</option>
                <option>LGU</option>
            </select>
        </div>
 <div className="panel">
            <div className="table-wrap">
                <table className="data-table">
                    <thead>
                        <tr>
                            <th>Organization</th>
                            <th>Type</th>
                            <th>City</th>
                            <th>Status</th>
                            <th>Owner</th>
                            <th>Actions</th>
                        </tr>
                    </thead>
                    <tbody>
                        {list.map(o => <tr key={o.id}>
                            <td className="table-title">{o.name}</td>
                            <td>{organizationLabel(o)}</td>
                            <td>{o.type === 'lgu' ? orgJurisdiction(o) : '—'}</td>
                            <td>
                                <span className={'status-text ' + (organizationAccountStatus(o) === 'Active' ? 'active' : 'cancelled')}>
                                    {organizationAccountStatus(o)}{FIREBASE_ADMIN_ENABLED && !o.verified ? ' / Verification pending' : ''}
                                </span>
                            </td>
                            <td>{o.ownerName}</td>
                            <td>
                                <div className="table-actions">
                                    <button className="mini-btn" onClick={() => { ui.platformView = o.id; update(); }}>View</button>
                                    {!FIREBASE_ADMIN_ENABLED && <button className="mini-btn" onClick={() => { initOrgForm(o); go('create-account'); }}>Edit</button>}
                                </div>
                            </td>
                        </tr>)}
                    </tbody>
                </table>
            </div>
            {!list.length && <TableEmpty message="No organizations found." reset={() => { ui.platformQuery = ''; ui.platformTypeFilter = 'All types'; update(); }}/>}
        </div>
 {selected && <section className="panel padded organization-detail">
            <div className="surface-header">
                <h2 className="panel-title">{selected.name}</h2>
                <button className="icon-btn" aria-label="Close organization details" onClick={() => { ui.platformView = ''; update(); }}>
                    <Icon name="close"/>
                </button>
            </div>
            <div className="detail-meta">
                <span>{organizationLabel(selected)}</span>
                {selected.type === 'school' && <span>
                    {selected.schoolSector === 'public' ? 'Public' : selected.schoolSector === 'private' ? 'Private' : 'School type needs confirmation'}
                </span>}
                <span>{selected.contactEmail}</span>
                {selected.type === 'lgu' && <span>{orgJurisdiction(selected)}</span>}
            </div>
            <div className="editor-actions">
                {FIREBASE_ADMIN_ENABLED && organizationAccountStatus(selected) === 'Active' && <>
                    {!selected.verified && <Btn onClick={() => confirmAction('Verify this organization?', 'Verify the organization’s identity before enabling administrator sign-in.',
                        selected.type === 'lgu' ? 'Verify LGU' : 'Verify school', () => changeOrgStatus(selected.id, 'verified'), false)}>
                        {selected.type === 'lgu' ? 'Verify LGU' : 'Verify school'}
                    </Btn>}
                    <Btn kind="secondary" onClick={() => {
                        initOrgForm();
                        ui.orgExistingId = selected.id;
                        ui.orgType = selected.type;
                        go('create-account');
                    }}>Add administrator</Btn>
                </>}
                {organizationAccountStatus(selected) === 'Active' && <Btn kind="danger" onClick={() => {
                    ui.suspensionReason = '';
                    confirmAction('Suspend organization?', 'Suspend “' + selected.name + '”? Its administrator access will be blocked.',
                        'Suspend', () => changeOrgStatus(selected.id, 'suspended'), true, FIREBASE_ADMIN_ENABLED);
                }}>Suspend</Btn>}
                {organizationAccountStatus(selected) === 'Suspended' && <Btn onClick={() => confirmAction('Reactivate organization?', `Reactivate “${selected.name}”?`, 'Reactivate', () => changeOrgStatus(selected.id, 'pending'), false)}>Reactivate</Btn>}
            </div>
        </section>}

 </>;
}
function CreateAccount() {
    const existing = platform.organizations.find(o => o.id === ui.orgExistingId);
    return <>
        <PageHead title={ui.orgEditId ? 'Edit organization' : 'Create account'}>
            <Btn kind="secondary" onClick={() => go('organizations')}>Back to organizations</Btn>
        </PageHead>
        <section className="panel padded provision-panel">
            <h2 className="panel-title">Organization details</h2>
            <div className="form-group">
                <label htmlFor="organization-type" className="form-label">Organization type</label>
                <select id="organization-type" className="select-field" value={ui.orgType} disabled={!!(ui.orgEditId || existing)} onChange={(e: any) => { ui.orgType = e.target.value; ui.orgJurisdiction = ''; ui.orgError = ''; update(); }}>
                    <option value="school">School / University</option>
                    <option value="lgu">LGU</option>
                </select>
            </div>
 {existing && <AppField label="Organization" value={existing.name} onChange={() => {}} disabled/>}
 {!ui.orgExistingId && <>
 <AppField label="Official organization name" value={ui.orgName} onChange={v => { ui.orgName = v; ui.orgError = ''; update(); }} required/>
 <AppField label="Short name" value={ui.orgShortName} onChange={v => { ui.orgShortName = v; ui.orgError = ''; update(); }} required/>
 {ui.orgType === 'school' && <div className="form-group">
                <label className="form-label" htmlFor="school-sector">School type *</label>
                <select id="school-sector" className="select-field" value={ui.orgSector} onChange={(e: any) => { ui.orgSector = e.target.value; ui.orgError = ''; update(); }}>
                    <option value="">Select school type</option>
                    <option value="public">Public</option>
                    <option value="private">Private</option>
                </select>
            </div>}
 {ui.orgType === 'lgu' && <GeoPicker value={ui.orgJurisdiction} disabled={!!ui.orgEditId} onChange={code => { ui.orgJurisdiction = code; ui.orgError = ''; update(); }}/>}
 </>}
 <AppField label="Administrator name" value={ui.orgOwner} onChange={v => { ui.orgOwner = v; ui.orgError = ''; update(); }} required/>
 <AppField label="Contact email" kind="email" value={ui.orgEmail} onChange={v => { ui.orgEmail = v; ui.orgError = ''; update(); }} required/>
 {ui.orgError && <div className="form-error" role="alert">{ui.orgError}</div>}
 <div className="editor-actions">
                <Btn kind="secondary" onClick={() => go('organizations')}>Cancel</Btn>
                <Btn onClick={reviewOrganization}>{ui.orgEditId ? 'Review changes' : 'Review account'}</Btn>
            </div>
        </section>
    </>;
}

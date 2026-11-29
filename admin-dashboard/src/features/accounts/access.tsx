function AccountAccess() {
    return <>
        <PageHead title="Account access"/>
        <div className="panel">
            <div className="table-wrap">
                <table className="data-table">
                    <thead>
                        <tr>
                            <th>Name</th>
                            <th>Email</th>
                            <th>Organization</th>
                            <th>Role</th>
                            <th>Status</th>
                            <th>Actions</th>
                        </tr>
                    </thead>
                    <tbody>
                        {platform.access.map(m => <tr key={m.id}>
                            <td className="table-title">{m.name}</td>
                            <td>{m.email}</td>
                            <td>{platform.organizations.find(o => o.id === m.orgId)?.name || '—'}</td>
                            <td>
                                {m.role === 'lgu_admin' ? 'LGU admin' : m.role === 'organization_owner' ? 'Owner' : 'Admin'}
                            </td>
                            <td>{m.status}</td>
                            <td>
                                <div className="table-actions">
                                    {m.status === 'Active' ? <button className="mini-btn danger" onClick={() => confirmAction('Revoke account access?', `Revoke access for “${m.name}” to this organization?`, 'Revoke access', () => changeAccess(m.id, 'Revoked'))}>Revoke</button> : <button className="mini-btn" onClick={() => confirmAction('Restore account access?', `Restore access for “${m.name}”?`, 'Restore access', () => changeAccess(m.id, 'Active'), false)}>Restore</button>}
                                </div>
                            </td>
                        </tr>)}
                    </tbody>
                </table>
            </div>
        </div>
    </>;
}
function changeAccess(id: string, status: 'Active' | 'Revoked') {
    if (FIREBASE_ADMIN_ENABLED) {
        void updateFirebasePlatform('system/members/' + id, { status }, status === 'Revoked' ? 'Access revoked.' : 'Access restored.');
        return;
    }
    if (session?.role !== 'system_admin' || !DEV_ENABLED)
        return;
    const member = platform.access.find(m => m.id === id);
    if (!member)
        return;
    const before = platform;
    platform = { ...platform, access: platform.access.map(m => m.id === id ? { ...m, status } : m) };
    platformAudit(status === 'Revoked' ? 'Revoked access' : 'Restored access', member.name);
    if (!savePlatform()) {
        platform = before;
        ui.modal = null;
        toast('Could not save the change.', 'error');
        return;
    }
    ui.modal = null;
    toast(status === 'Revoked' ? 'Access revoked locally.' : 'Access restored locally.');
    update();
}

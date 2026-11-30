function CoAdmins() {
    return <>
        <PageHead title="Co-admins"/>
        <section className="panel padded" style={{ marginBottom: '19px' }}>
            <h2 className="panel-title">Invite a co-admin</h2>
            <div className="split-invite">
                <div>
                    <label className="form-label" htmlFor="invite-email">Email address</label>
                    <input className={'field ' + (ui.inviteError ? 'invalid' : '')} id="invite-email" type="email" placeholder="name@school.edu" value={ui.inviteEmail} onChange={(e: any) => { ui.inviteEmail = e.target.value; ui.inviteError = ''; update(); }} aria-invalid={!!ui.inviteError}/>
                </div>
                <div>
                    <label className="form-label" htmlFor="invite-role">Role</label>
                    <select className="select-field" id="invite-role" value={ui.inviteRole} onChange={(e: any) => { ui.inviteRole = e.target.value; update(); }}>
                        <option>Admin</option>
                    </select>
                </div>
                <Btn icon="plus" disabled={FIREBASE_ADMIN_ENABLED && ui.confirmBusy} onClick={saveInvite}>Invite</Btn>
            </div>
            {ui.inviteError && <div className="form-error" role="alert">{ui.inviteError}</div>}
        </section>
  <div className="panel">
            <div className="table-wrap">
                <table className="data-table">
                    <thead><tr><th>Name</th><th>Email</th><th>Role</th><th>Status</th><th>Actions</th></tr></thead>
                    <tbody>
                        {db.members.map(m => <tr key={m.id}>
                            <td className="table-title">{m.name}</td>
                            <td>{m.email}</td>
                            <td>{m.role}</td>
                            <td>
                                <span className={'status-text ' + (m.status === 'Active' ? 'active' : 'scheduled')}>
                                    {m.status}
                                </span>
                            </td>
                            <td>
                                <div className="table-actions">
                                    {m.role === 'Owner' || FIREBASE_ADMIN_ENABLED && !m.manageable ? <span className="quiet">—</span> : m.status === 'Invited' ? <>
                                        <button className="mini-btn" onClick={() => {
                    if (FIREBASE_ADMIN_ENABLED) { void changeFirebaseCoAdmin('resend', m); return; }
                    db.members = db.members.map(x => x.id === m.id ? { ...x, invitedAt: new Date().toISOString() } : x);
                    audit('Resent invitation', m.email, m.id);
                    persist();
                    toast('Resend recorded locally. No email was sent.');
                }}>Resend</button>
                                        <button className="mini-btn danger" onClick={() => confirmAction('Cancel invitation?', `Cancel the invitation for ${m.email}?`, 'Cancel invite', () => {
                    if (FIREBASE_ADMIN_ENABLED) { void changeFirebaseCoAdmin('revoke', m); return; }
                    db.members = db.members.filter(x => x.id !== m.id);
                    audit('Cancelled invitation', m.email, m.id);
                    persist();
                    ui.modal = null;
                    update();
                    toast('Invitation cancelled.');
                })}>Cancel invite</button>
                                    </> : <button className="mini-btn danger" onClick={() => confirmAction('Remove co-admin?', `Remove ${m.name} (${m.email}) from this organization?`, 'Remove', () => {
                    if (FIREBASE_ADMIN_ENABLED) { void changeFirebaseCoAdmin('revoke', m); return; }
                    db.members = db.members.filter(x => x.id !== m.id);
                    audit('Removed co-admin', m.email, m.id);
                    persist();
                    ui.modal = null;
                    update();
                    toast('Co-admin removed.');
                })}>Remove</button>}
                                </div>
                            </td>
                        </tr>)}
                    </tbody>
                </table>
            </div>
        </div>
    </>;
}

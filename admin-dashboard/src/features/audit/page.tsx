function filteredEvents() {
    return [...db.events].filter(a => {
        if (ui.auditAdmin !== 'All admins' && a.actor !== ui.auditAdmin)
            return false;
        if (ui.auditAction !== 'All actions' && a.action !== ui.auditAction)
            return false;
        const d = localPHT(a.at).slice(0, 10);
        if (ui.auditFrom && d < ui.auditFrom)
            return false;
        if (ui.auditTo && d > ui.auditTo)
            return false;
        return true;
    }).sort((a, b) => sortDesc(a.at, b.at));
}
function AuditLog() {
    const rows = filteredEvents();
    const admins = ['All admins', ...new Set(db.events.map(x => x.actor))];
    const actions = ['All actions', ...new Set(db.events.map(x => x.action))];
    return <>
        <PageHead title="Audit log">
            <Btn kind="secondary" icon="download" onClick={() => exportCSV(rows)}>Export CSV</Btn>
        </PageHead>
        <div className="filters">
            <select className="select-field" aria-label="Filter audit by admin" value={ui.auditAdmin} onChange={(e: any) => { ui.auditAdmin = e.target.value; update(); }}>
                {admins.map(x => <option key={x}>{x}</option>)}
            </select>
            <select className="select-field" aria-label="Filter audit by action" value={ui.auditAction} onChange={(e: any) => { ui.auditAction = e.target.value; update(); }}>
                {actions.map(x => <option key={x}>{x}</option>)}
            </select>
            <input type="date" className="field date-filter" aria-label="From date" value={ui.auditFrom} onChange={(e: any) => { ui.auditFrom = e.target.value; update(); }}/>
            <input type="date" className="field date-filter" aria-label="To date" value={ui.auditTo} onChange={(e: any) => { ui.auditTo = e.target.value; update(); }}/>
            <Btn kind="secondary" onClick={() => {
            ui.auditAdmin = 'All admins';
            ui.auditAction = 'All actions';
            ui.auditFrom = '';
            ui.auditTo = '';
            update();
        }}>Clear filters</Btn>
        </div>
    <div className="panel">
            {rows.length ? <div className="table-wrap">
                <table className="data-table">
                    <thead>
                        <tr><th>Date and time (PHT)</th><th>Admin</th><th>Action</th><th>Type</th><th>Record</th></tr>
                    </thead>
                    <tbody>
                        {rows.map(a => <tr key={a.id}>
                            <td className="no-wrap">{displayDateTime(a.at)}</td>
                            <td>{a.actor}</td>
                            <td>{a.action}</td>
                            <td>{auditType(a)}</td>
                            <td>
                                <button className="mini-btn" onClick={() => { ui.modal = { type: 'audit', title: 'Audit details', eventId: a.id }; update(); }}>
                                    {a.record}
                                </button>
                            </td>
                        </tr>)}
                    </tbody>
                </table>
            </div> : <TableEmpty reset={() => {
                ui.auditAdmin = 'All admins';
                ui.auditAction = 'All actions';
                ui.auditFrom = '';
                ui.auditTo = '';
                update();
            }}/>}
        </div>
    </>;
}

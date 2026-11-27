function Campuses() {
    const current = db.campuses.filter(c => c.active);
    return <>
        <PageHead title="Campuses and levels">
            <Btn icon="plus" onClick={() => {
            ui.dialogCampus = null;
            ui.geoOpen = false;
            ui.modal = { type: 'campus', title: 'Add campus' };
            update();
        }}>Add campus</Btn>
        </PageHead>
        <div className="panel">
            {!current.length ? <TableEmpty message="No campuses yet. Add a campus to get started."/> : <div className="table-wrap">
                <table className="data-table">
                    <thead>
                        <tr><th>Campus</th><th>City</th><th>Levels offered</th><th>Followers</th><th>Actions</th></tr>
                    </thead>
                    <tbody>
                        {current.map(c => <tr key={c.id}>
                            <td className="table-title">{c.name}</td>
                            <td>{c.city}</td>
                            <td>{c.levels.join(', ')}</td>
                            <td>{safeNumber(c.followers)}</td>
                            <td>
                                <div className="table-actions">
                                    <button className="mini-btn" onClick={() => {
                    ui.dialogCampus = { ...c, jurisdictionId: canonicalGeo(c.jurisdictionId || c.city) };
                    ui.geoOpen = false;
                    ui.modal = { type: 'campus', title: 'Edit campus' };
                    update();
                }}>Edit</button>
                                    <button className="mini-btn danger" aria-label={'Delete ' + c.name} onClick={() => requestDeleteCampus(c.id)}>Delete</button>
                                </div>
                            </td>
                        </tr>)}
                    </tbody>
                </table>
            </div>}
        </div>
    </>;
}
